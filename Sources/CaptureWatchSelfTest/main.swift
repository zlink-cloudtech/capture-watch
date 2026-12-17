import Foundation
import CaptureWatchCore

var failures = 0
func check(_ cond: Bool, _ name: String, line: Int = #line) {
    if cond { print("ok   \(name)") } else { failures += 1; print("FAIL \(name) (line \(line))") }
}

do {
    let hub = EventHub()
    let t0 = Date(timeIntervalSince1970: 100)
    let s = hub.process(CaptureEvent(kind: .microphone, state: .start, key: "pid:1", pid: 1, processName: "A", timestamp: t0))
    check(s?.notify == true, "start notifies")
    check(hub.process(CaptureEvent(kind: .microphone, state: .start, key: "pid:1", timestamp: t0)) == nil, "duplicate start ignored")
    let e = hub.process(CaptureEvent(kind: .microphone, state: .stop, key: "pid:1", timestamp: t0.addingTimeInterval(5)))
    check(e?.event.durationSeconds == 5, "stop carries duration")
    check(e?.event.processName == "A", "stop inherits process name")
    check(hub.process(CaptureEvent(kind: .microphone, state: .stop, key: "pid:1", timestamp: t0)) == nil, "unpaired stop ignored")
    check(hub.active.isEmpty, "no active sessions left")
}
do {
    let hub = EventHub(allowlist: ["us.zoom.xos"])
    let d = hub.process(CaptureEvent(kind: .screen, state: .start, key: "0x1", bundleId: "us.zoom.xos"))
    check(d?.notify == false, "allowlist suppresses notification")
}
do {
    let hub = EventHub(oneShotDebounce: 2)
    let t0 = Date()
    check(hub.process(CaptureEvent(kind: .screenshot, state: .oneShot, key: "pid:9", timestamp: t0)) != nil, "first screenshot")
    check(hub.process(CaptureEvent(kind: .screenshot, state: .oneShot, key: "pid:9", timestamp: t0.addingTimeInterval(1))) == nil, "screenshot debounced")
    check(hub.process(CaptureEvent(kind: .screenshot, state: .oneShot, key: "pid:9", timestamp: t0.addingTimeInterval(3))) != nil, "screenshot after window")
}

func line(_ msg: String, proc: String = "/usr/libexec/replayd") -> String {
    let obj: [String: Any] = ["timestamp": "2026-12-16 17:40:00.123456+0800", "processImagePath": proc, "eventMessage": msg]
    return String(data: try! JSONSerialization.data(withJSONObject: obj), encoding: .utf8)!
}
do {
    // Samples captured from replayd on macOS 27.0 (26A8425).
    let p = ReplaydLogParser()
    check(p.parse(line: line(" [INFO] -[RPConnectionManager processNewConnection:]:224 accepted client connection PID: 67641")) == nil, "pid line yields no event")
    let s = p.parse(line: line(" [INFO] -[SCMediaAttributionManager updateScreenCaptureDidStart:withAuditToken:isLegacy:]:165 0x7a9102fc30 hasStarted=1"))
    check(s?.action == .start(sessionKey: "0x7a9102fc30", pid: 67641), "recording start with pid")
    check(p.parse(line: line(" [INFO] -[SCMediaAttributionManager updateScreenCaptureDidStart:withAuditToken:isLegacy:]:165 0x7a9102fc30 hasStarted=1")) == nil, "repeat start ignored")
    let e = p.parse(line: line(" [INFO] -[SCMediaAttributionManager updateScreenCaptureDidStart:withAuditToken:isLegacy:]:165 0x7a9102fc30 hasStarted=0"))
    check(e?.action == .stop(sessionKey: "0x7a9102fc30"), "recording stop")
    _ = p.parse(line: line(" [INFO] -[RPConnectionManager processNewConnection:]:224 accepted client connection PID: 42"))
    let o = p.parse(line: line(" [INFO] -[RPRecordingManager captureScreenshot:withRect:contentFilter:properties:completionHandler:]:1603"))
    check(o?.action == .screenshot(pid: 42), "screenshot with pid")
    check(p.parse(line: line("hasStarted=1", proc: "/usr/sbin/screencapture")) == nil, "other process ignored")
    check(p.parse(line: "not json") == nil, "garbage ignored")
    check(p.parse(line: line("x", proc: "/usr/libexec/replayd")) == nil, "unrelated message ignored")
}

do {
    // Real sequence for one `screencapture -x`: screenshot, then a short attribution session.
    let p = ReplaydLogParser()
    _ = p.parse(line: line(" [INFO] -[RPConnectionManager processNewConnection:]:224 accepted client connection PID: 7"))
    check(p.parse(line: line(" [INFO] -[RPRecordingManager captureScreenshot:withRect:contentFilter:properties:completionHandler:]:1603"))?.action == .screenshot(pid: 7), "screenshot reported")
    check(p.parse(line: line(" [INFO] -[SCMediaAttributionManager updateScreenCaptureDidStart:withAuditToken:isLegacy:]:165 0xaa hasStarted=1")) == nil, "screenshot session start suppressed")
    check(p.parse(line: line(" [INFO] -[SCMediaAttributionManager updateScreenCaptureDidStart:withAuditToken:isLegacy:]:165 0xaa hasStarted=0")) == nil, "screenshot session stop suppressed")
    check(p.parse(line: line(" [INFO] -[SCMediaAttributionManager updateScreenCaptureDidStart:withAuditToken:isLegacy:]:165 0xbb hasStarted=1"))?.action == .start(sessionKey: "0xbb", pid: 7), "later recording still reported")
}

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
