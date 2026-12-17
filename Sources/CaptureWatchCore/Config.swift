import Foundation

public struct Config: Codable, Equatable {
    /// Bundle ids or process names that are logged but do not raise a notification.
    public var allowlist: [String]
    public var sound: Bool
    public var notifyOnStop: Bool

    public init(allowlist: [String] = [], sound: Bool = true, notifyOnStop: Bool = true) {
        self.allowlist = allowlist; self.sound = sound; self.notifyOnStop = notifyOnStop
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        allowlist = try c.decodeIfPresent([String].self, forKey: .allowlist) ?? []
        sound = try c.decodeIfPresent(Bool.self, forKey: .sound) ?? true
        notifyOnStop = try c.decodeIfPresent(Bool.self, forKey: .notifyOnStop) ?? true
    }

    public static func load(from url: URL) -> Config {
        if let data = try? Data(contentsOf: url), let c = try? JSONDecoder().decode(Config.self, from: data) { return c }
        let c = Config()
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if !FileManager.default.fileExists(atPath: url.path), let d = try? enc.encode(c) { try? d.write(to: url) }
        return c
    }
}
