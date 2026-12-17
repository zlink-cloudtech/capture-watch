import CoreAudio
import Foundation
import CaptureWatchCore

/// Microphone use per process (kAudioProcessPropertyIsRunningInput) and
/// system-audio taps (kAudioHardwarePropertyTapList). Polls on CoreAudio
/// property-change callbacks plus a 2s safety timer.
final class AudioMonitor {
    var onEvent: ((CaptureEvent) -> Void)?
    private let queue = DispatchQueue(label: "capturewatch.audio")
    private var micPids: Set<Int32> = []
    private var taps: Set<AudioObjectID> = []
    private var timer: DispatchSourceTimer?
    private var listenedProcesses: Set<AudioObjectID> = []

    private static let system = AudioObjectID(kAudioObjectSystemObject)

    func start() {
        var procList = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                  mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(Self.system, &procList, queue) { [weak self] _, _ in self?.refresh() }
        var tapList = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTapList,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(Self.system, &tapList, queue) { [weak self] _, _ in self?.refresh() }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 2)
        t.setEventHandler { [weak self] in self?.refresh() }
        t.resume()
        timer = t
    }

    private func objectList(_ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Self.system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(Self.system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private func u32(_ obj: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var v: UInt32 = 0; var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &v) == noErr ? v : nil
    }

    private func pid(_ obj: AudioObjectID) -> Int32? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var v: pid_t = 0; var size = UInt32(MemoryLayout<pid_t>.size)
        return AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &v) == noErr ? v : nil
    }

    private func bundleId(_ obj: AudioObjectID) -> String? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var s: Unmanaged<CFString>?; var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &s) == noErr, let v = s?.takeRetainedValue() else { return nil }
        let str = v as String
        return str.isEmpty ? nil : str
    }

    private func refresh() {
        let me = getpid()
        var nowMic: [Int32: String?] = [:]
        for obj in objectList(kAudioHardwarePropertyProcessObjectList) {
            if !listenedProcesses.contains(obj) {
                listenedProcesses.insert(obj)
                var a = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningInput, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
                AudioObjectAddPropertyListenerBlock(obj, &a, queue) { [weak self] _, _ in self?.refresh() }
            }
            guard u32(obj, kAudioProcessPropertyIsRunningInput) == 1, let p = pid(obj), p != me else { continue }
            nowMic[p] = bundleId(obj)
        }
        for (p, b) in nowMic where !micPids.contains(p) {
            emit(CaptureEvent(kind: .microphone, state: .start, key: "pid:\(p)", pid: p,
                              processName: ProcessInfoLookup.name(pid: p), bundleId: b ?? ProcessInfoLookup.bundleId(pid: p)))
        }
        for p in micPids where nowMic[p] == nil {
            emit(CaptureEvent(kind: .microphone, state: .stop, key: "pid:\(p)", pid: p))
        }
        micPids = Set(nowMic.keys)

        let nowTaps = Set(objectList(kAudioHardwarePropertyTapList))
        for t in nowTaps.subtracting(taps) {
            emit(CaptureEvent(kind: .audioTap, state: .start, key: "tap:\(t)", processName: "Core Audio Process Tap #\(t)"))
        }
        for t in taps.subtracting(nowTaps) {
            emit(CaptureEvent(kind: .audioTap, state: .stop, key: "tap:\(t)"))
        }
        taps = nowTaps
    }

    private func emit(_ e: CaptureEvent) {
        DispatchQueue.main.async { [weak self] in self?.onEvent?(e) }
    }
}
