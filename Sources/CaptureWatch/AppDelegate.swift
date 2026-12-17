import AppKit
import CaptureWatchCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let notifier = Notifier()
    private let audio = AudioMonitor()
    private let camera = CameraMonitor()
    private let screen = ScreenCaptureMonitor()
    private var hub = EventHub()
    private var log: EventLog!
    private var config = Config()
    private var paused = false
    private var screenHealthy = true
    private var recent: [CaptureEvent] = []

    static let supportDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/CaptureWatch")
    static let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/CaptureWatch/events.jsonl")
    static var configURL: URL { supportDir.appendingPathComponent("config.json") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        config = Config.load(from: Self.configURL)
        hub = EventHub(allowlist: Set(config.allowlist))
        notifier.sound = config.sound
        log = EventLog(url: Self.logURL)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        notifier.setup()
        for m in [audio.onEventSetter, camera.onEventSetter, screen.onEventSetter] { m { [weak self] e in self?.handle(e) } }
        screen.onHealthChange = { [weak self] ok in self?.screenHealthy = ok; self?.render() }
        audio.start(); camera.start(); screen.start()
        render()
    }

    private func handle(_ e: CaptureEvent) {
        guard let d = hub.process(e) else { return }
        log.append(d.event, notified: d.notify && !paused)
        recent.insert(d.event, at: 0); if recent.count > 10 { recent.removeLast() }
        let wantsNotify = d.event.state != .stop || config.notifyOnStop
        if d.notify && !paused && wantsNotify { notifier.notify(d.event) }
        render()
    }

    private func render() {
        let active = hub.active.values.sorted { $0.timestamp < $1.timestamp }
        let symbol = active.isEmpty ? "eye" : "record.circle.fill"
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "CaptureWatch") {
            img.isTemplate = active.isEmpty
            statusItem.button?.image = active.isEmpty ? img : img.withSymbolConfiguration(.init(paletteColors: [.systemRed]))
        }
        statusItem.button?.title = active.isEmpty ? "" : " \(active.count)"

        let menu = NSMenu()
        menu.addItem(withTitle: active.isEmpty ? "当前无捕捉活动" : "正在进行：", action: nil, keyEquivalent: "")
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        for a in active { menu.addItem(withTitle: "  \(a.kind.title) · \(a.processLabel) · 自 \(f.string(from: a.timestamp))", action: nil, keyEquivalent: "") }
        if !screenHealthy { menu.addItem(withTitle: "⚠️ 屏幕检测降级（log stream 重启中）", action: nil, keyEquivalent: "") }
        if !recent.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "最近事件：", action: nil, keyEquivalent: "")
            for r in recent { menu.addItem(withTitle: "  \(f.string(from: r.timestamp)) \(r.kind.title) \(r.state.rawValue) · \(r.processLabel)", action: nil, keyEquivalent: "") }
        }
        menu.addItem(.separator())
        let pause = NSMenuItem(title: paused ? "恢复提醒" : "暂停提醒", action: #selector(togglePause), keyEquivalent: "")
        pause.target = self; menu.addItem(pause)
        let showLog = NSMenuItem(title: "打开事件日志", action: #selector(openLog), keyEquivalent: "l")
        showLog.target = self; menu.addItem(showLog)
        let cfg = NSMenuItem(title: "编辑配置（白名单）", action: #selector(openConfig), keyEquivalent: ",")
        cfg.target = self; menu.addItem(cfg)
        let privacy = NSMenuItem(title: "打开隐私与安全性设置", action: #selector(openPrivacy), keyEquivalent: "")
        privacy.target = self; menu.addItem(privacy)
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 CaptureWatch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func togglePause() { paused.toggle(); render() }
    @objc private func openLog() {
        if !FileManager.default.fileExists(atPath: Self.logURL.path) { FileManager.default.createFile(atPath: Self.logURL.path, contents: nil) }
        NSWorkspace.shared.open(Self.logURL)
    }
    @objc private func openConfig() { NSWorkspace.shared.open(Self.configURL) }
    @objc private func openPrivacy() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") { NSWorkspace.shared.open(u) }
    }
}

private extension AudioMonitor { var onEventSetter: (@escaping (CaptureEvent) -> Void) -> Void { { self.onEvent = $0 } } }
private extension CameraMonitor { var onEventSetter: (@escaping (CaptureEvent) -> Void) -> Void { { self.onEvent = $0 } } }
private extension ScreenCaptureMonitor { var onEventSetter: (@escaping (CaptureEvent) -> Void) -> Void { { self.onEvent = $0 } } }
