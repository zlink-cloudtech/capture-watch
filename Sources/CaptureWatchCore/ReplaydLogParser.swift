import Foundation

/// Turns `log stream --style ndjson` lines from replayd (ScreenCaptureKit daemon)
/// into screen capture events. Verified on macOS 27.0 (26A8425):
///   "-[RPConnectionManager processNewConnection:]:224 accepted client connection PID: 123"
///   "-[SCMediaAttributionManager updateScreenCaptureDidStart:withAuditToken:isLegacy:]:165 0xabc hasStarted=1"
///   "-[RPRecordingManager captureScreenshot:..."
///   "-[RPRecordingManager applicationDisconnectedWithBundleID:withProcessIdentifier:]..."
public final class ReplaydLogParser {
    public struct Output: Equatable {
        public enum Action: Equatable {
            case start(sessionKey: String, pid: Int32?)
            case stop(sessionKey: String)
            case screenshot(pid: Int32?)
        }
        public var action: Action
        public var timestamp: Date
    }

    private var lastClientPid: Int32?
    /// replayd wraps every screenshot in a short attribution session; those are
    /// reported as the screenshot only.
    private var pendingScreenshotAt: Date?
    private var suppressed: Set<String> = []
    /// sessionKey -> pid captured at start
    public private(set) var sessions: [String: Int32?] = [:]

    public init() {}

    static let pidRegex = try! NSRegularExpression(pattern: "accepted client connection PID: (\\d+)")
    static let attrRegex = try! NSRegularExpression(pattern: "updateScreenCaptureDidStart:withAuditToken:isLegacy:\\]:\\d+ (0x[0-9a-fA-F]+) hasStarted=([01])")

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSZ"
        return f
    }()

    private func capture(_ re: NSRegularExpression, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (1..<m.numberOfRanges).map { ns.substring(with: m.range(at: $0)) }
    }

    public func parse(line: String) -> Output? {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let msg = obj["eventMessage"] as? String else { return nil }
        if let path = obj["processImagePath"] as? String, !path.hasSuffix("/replayd") { return nil }
        let ts = (obj["timestamp"] as? String).flatMap { Self.dateFormatter.date(from: $0) } ?? Date()

        if let g = capture(Self.pidRegex, msg), let pid = Int32(g[0]) {
            lastClientPid = pid
            return nil
        }
        if let g = capture(Self.attrRegex, msg) {
            let key = g[0]
            if g[1] == "1" {
                if sessions[key] != nil || suppressed.contains(key) { return nil }
                if let t = pendingScreenshotAt, ts.timeIntervalSince(t) < 3 {
                    pendingScreenshotAt = nil
                    suppressed.insert(key)
                    return nil
                }
                sessions[key] = lastClientPid
                return Output(action: .start(sessionKey: key, pid: lastClientPid), timestamp: ts)
            } else {
                if suppressed.remove(key) != nil { return nil }
                guard sessions.removeValue(forKey: key) != nil else { return nil }
                return Output(action: .stop(sessionKey: key), timestamp: ts)
            }
        }
        if msg.contains("-[RPRecordingManager captureScreenshot:") {
            pendingScreenshotAt = ts
            return Output(action: .screenshot(pid: lastClientPid), timestamp: ts)
        }
        return nil
    }
}
