import Foundation

/// Pairs start/stop events, drops duplicates and applies the allowlist.
/// Not thread-safe: call from one queue (the app uses the main queue).
public final class EventHub {
    public struct Decision: Equatable {
        public var event: CaptureEvent
        public var notify: Bool
    }

    public private(set) var active: [String: CaptureEvent] = [:]
    public var allowlist: Set<String>
    public var oneShotDebounce: TimeInterval
    private var lastOneShot: [String: Date] = [:]

    public init(allowlist: Set<String> = [], oneShotDebounce: TimeInterval = 2) {
        self.allowlist = allowlist
        self.oneShotDebounce = oneShotDebounce
    }

    private func activeKey(_ e: CaptureEvent) -> String { "\(e.kind.rawValue)|\(e.key)" }

    private func isAllowed(_ e: CaptureEvent) -> Bool {
        if let b = e.bundleId, allowlist.contains(b) { return true }
        if let n = e.processName, allowlist.contains(n) { return true }
        return false
    }

    /// Returns nil when the event is a duplicate and should be ignored entirely.
    public func process(_ incoming: CaptureEvent) -> Decision? {
        var e = incoming
        let k = activeKey(e)
        switch e.state {
        case .start:
            if active[k] != nil { return nil }
            active[k] = e
        case .stop:
            guard let started = active.removeValue(forKey: k) else { return nil }
            e.durationSeconds = e.timestamp.timeIntervalSince(started.timestamp)
            if e.pid == nil { e.pid = started.pid }
            if e.processName == nil { e.processName = started.processName }
            if e.bundleId == nil { e.bundleId = started.bundleId }
        case .oneShot:
            if let last = lastOneShot[k], e.timestamp.timeIntervalSince(last) < oneShotDebounce { return nil }
            lastOneShot[k] = e.timestamp
        }
        return Decision(event: e, notify: !isAllowed(e))
    }

    /// Stop every active session whose key matches (used when a device/process disappears).
    public func stopAll(where predicate: (CaptureEvent) -> Bool, at date: Date = Date()) -> [Decision] {
        let matches = active.values.filter(predicate)
        return matches.compactMap { s in
            process(CaptureEvent(kind: s.kind, state: .stop, key: s.key, timestamp: date))
        }
    }
}
