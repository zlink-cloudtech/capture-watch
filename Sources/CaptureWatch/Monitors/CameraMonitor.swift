import CoreMediaIO
import Foundation
import CaptureWatchCore

/// Camera in-use via kCMIODevicePropertyDeviceIsRunningSomewhere (device level;
/// macOS does not expose the client process here). Polled every 1.5s, which also
/// covers hot-plugged cameras.
final class CameraMonitor {
    var onEvent: ((CaptureEvent) -> Void)?
    private let queue = DispatchQueue(label: "capturewatch.camera")
    private var running: Set<CMIOObjectID> = []
    private var timer: DispatchSourceTimer?

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 1.5)
        t.setEventHandler { [weak self] in self?.refresh() }
        t.resume()
        timer = t
    }

    private func devices() -> [CMIOObjectID] {
        var addr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                             mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                             mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        let sys = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(sys, &addr, 0, nil, &size) == 0, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(sys, &addr, 0, nil, size, &used, &ids) == 0 else { return [] }
        return ids
    }

    private func isRunning(_ dev: CMIOObjectID) -> Bool {
        var addr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                             mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                                             mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
        var v: UInt32 = 0; var used: UInt32 = 0
        return CMIOObjectGetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &v) == 0 && v != 0
    }

    private func name(_ dev: CMIOObjectID) -> String {
        var addr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOObjectPropertyName),
                                             mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                             mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var s: Unmanaged<CFString>?; var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<Unmanaged<CFString>?>.size), &used, &s) == 0,
              let v = s?.takeRetainedValue() else { return "摄像头 #\(dev)" }
        return v as String
    }

    private func refresh() {
        let now = Set(devices().filter(isRunning))
        for d in now.subtracting(running) {
            emit(CaptureEvent(kind: .camera, state: .start, key: "cam:\(d)", processName: "设备：\(name(d))"))
        }
        for d in running.subtracting(now) {
            emit(CaptureEvent(kind: .camera, state: .stop, key: "cam:\(d)"))
        }
        running = now
    }

    private func emit(_ e: CaptureEvent) {
        DispatchQueue.main.async { [weak self] in self?.onEvent?(e) }
    }
}
