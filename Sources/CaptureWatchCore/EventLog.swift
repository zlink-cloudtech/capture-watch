import Foundation

public final class EventLog {
    public let url: URL
    private let encoder: JSONEncoder

    public init(url: URL) {
        self.url = url
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    public func append(_ e: CaptureEvent, notified: Bool) {
        struct Row: Encodable { let event: CaptureEvent; let notified: Bool }
        guard var data = try? encoder.encode(Row(event: e, notified: notified)) else { return }
        data.append(0x0A)
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
