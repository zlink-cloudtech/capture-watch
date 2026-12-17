import Foundation
import UserNotifications
import CaptureWatchCore

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private var authorized = false
    var sound = true

    func setup() {
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        c.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            DispatchQueue.main.async { self.authorized = ok }
        }
    }

    func notify(_ e: CaptureEvent) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        let title: String
        var body = "进程：\(e.processLabel) · \(f.string(from: e.timestamp))"
        switch e.state {
        case .start: title = "🔴 \(e.kind.title)正在被使用"
        case .oneShot: title = "📸 刚刚发生了\(e.kind.title)"
        case .stop:
            title = "⚪️ \(e.kind.title)已停止"
            if let d = e.durationSeconds { body += " · 持续 \(Int(d.rounded())) 秒" }
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound && e.state != .stop { content.sound = .default }
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { err in
            if err != nil { Self.fallback(title: title, body: body) }
        }
    }

    /// Used when the user denied notification permission for the app bundle.
    static func fallback(title: String, body: String) {
        let esc: (String) -> String = { $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "display notification \"\(esc(body))\" with title \"\(esc(title))\""]
        try? p.run()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
