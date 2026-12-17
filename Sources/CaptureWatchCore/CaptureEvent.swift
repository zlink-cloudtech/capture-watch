import Foundation

public enum CaptureKind: String, Codable, CaseIterable, Sendable {
    case microphone, camera, screen, screenshot, audioTap

    public var title: String {
        switch self {
        case .microphone: return "麦克风"
        case .camera: return "摄像头"
        case .screen: return "屏幕录制"
        case .screenshot: return "截屏"
        case .audioTap: return "系统音频捕获"
        }
    }
}

public enum CaptureState: String, Codable, Sendable { case start, stop, oneShot }

public struct CaptureEvent: Codable, Equatable, Sendable {
    public var kind: CaptureKind
    public var state: CaptureState
    /// Stable key for pairing start/stop (e.g. device id, pid, session pointer).
    public var key: String
    public var pid: Int32?
    public var processName: String?
    public var bundleId: String?
    public var timestamp: Date
    public var durationSeconds: Double?

    public init(kind: CaptureKind, state: CaptureState, key: String, pid: Int32? = nil,
                processName: String? = nil, bundleId: String? = nil, timestamp: Date = Date(),
                durationSeconds: Double? = nil) {
        self.kind = kind; self.state = state; self.key = key; self.pid = pid
        self.processName = processName; self.bundleId = bundleId
        self.timestamp = timestamp; self.durationSeconds = durationSeconds
    }

    public var processLabel: String {
        let name = processName ?? bundleId ?? "未知进程"
        if let pid { return "\(name) (pid \(pid))" }
        return name
    }
}
