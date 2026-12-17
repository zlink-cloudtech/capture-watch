import Foundation
import CaptureWatchCore

/// Screen recording / screenshots via the unified log of replayd (the
/// ScreenCaptureKit daemon). Restarts `log stream` with backoff if it dies.
final class ScreenCaptureMonitor {
    var onEvent: ((CaptureEvent) -> Void)?
    var onHealthChange: ((Bool) -> Void)?
    private let parser = ReplaydLogParser()
    private let queue = DispatchQueue(label: "capturewatch.screen")
    private var process: Process?
    private var buffer = Data()
    private var backoff: TimeInterval = 1

    func start() { queue.async { self.launch() } }

    private func launch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = ["stream", "--style", "ndjson", "--level", "info",
                       "--predicate", "process == \"replayd\" AND (eventMessage CONTAINS \"accepted client connection PID\" OR eventMessage CONTAINS \"updateScreenCaptureDidStart\" OR eventMessage CONTAINS \"RPRecordingManager captureScreenshot\")"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            self?.queue.async { self?.consume(d) }
        }
        p.terminationHandler = { [weak self] _ in
            pipe.fileHandleForReading.readabilityHandler = nil
            guard let self else { return }
            self.queue.async {
                DispatchQueue.main.async { self.onHealthChange?(false) }
                let delay = self.backoff
                self.backoff = min(self.backoff * 2, 60)
                self.queue.asyncAfter(deadline: .now() + delay) { self.launch() }
            }
        }
        do {
            try p.run()
            process = p
            DispatchQueue.main.async { self.onHealthChange?(true) }
            queue.asyncAfter(deadline: .now() + 30) { [weak self] in if p.isRunning { self?.backoff = 1 } }
        } catch {
            DispatchQueue.main.async { self.onHealthChange?(false) }
            queue.asyncAfter(deadline: .now() + backoff) { self.launch() }
            backoff = min(backoff * 2, 60)
        }
    }

    func stop() { process?.terminationHandler = nil; process?.terminate() }

    private func consume(_ d: Data) {
        guard !d.isEmpty else { return }
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let lineData = buffer.subdata(in: buffer.startIndex..<nl)
            buffer.removeSubrange(buffer.startIndex...nl)
            guard let line = String(data: lineData, encoding: .utf8), let out = parser.parse(line: line) else { continue }
            let e: CaptureEvent
            switch out.action {
            case let .start(key, pid):
                e = CaptureEvent(kind: .screen, state: .start, key: key, pid: pid,
                                 processName: pid.flatMap(ProcessInfoLookup.name), bundleId: pid.flatMap(ProcessInfoLookup.bundleId),
                                 timestamp: out.timestamp)
            case let .stop(key):
                e = CaptureEvent(kind: .screen, state: .stop, key: key, timestamp: out.timestamp)
            case let .screenshot(pid):
                e = CaptureEvent(kind: .screenshot, state: .oneShot, key: "pid:\(pid.map(String.init) ?? "?")", pid: pid,
                                 processName: pid.flatMap(ProcessInfoLookup.name), bundleId: pid.flatMap(ProcessInfoLookup.bundleId),
                                 timestamp: out.timestamp)
            }
            DispatchQueue.main.async { [weak self] in self?.onEvent?(e) }
        }
    }
}
