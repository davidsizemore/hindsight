import Foundation
import CoreAudio
import CoreMediaIO

/// Watches whether the microphone or camera is in use by *any* app on the
/// system, which is a reliable proxy for "the user is on a video/audio call."
///
/// We only read each device's run-state (`…IsRunningSomewhere`); we never open
/// a capture stream, so this needs no microphone/camera permission and never
/// triggers a privacy prompt. Microphone activity alone covers virtually every
/// call (Zoom, Meet, Teams, FaceTime, Slack…) even when the camera is off.
final class MeetingMonitor {
    /// Invoked on the main queue whenever the in-call state flips.
    var onChange: ((Bool) -> Void)?

    private(set) var isInCall = false
    private var timer: Timer?

    /// Reading device run-state is cheap, so a coarse poll keeps the code
    /// simple and robust; a couple of seconds of latency before breaks pause
    /// is imperceptible.
    private let pollInterval: TimeInterval = 2.0

    func start() {
        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        let inCall = isMicrophoneActive() || isCameraActive()
        guard inCall != isInCall else { return }
        isInCall = inCall
        onChange?(inCall)
    }

    // MARK: - Microphone (CoreAudio)

    private func isMicrophoneActive() -> Bool {
        audioInputDevices().contains { device in
            deviceUInt32(device,
                         selector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                         scope: kAudioObjectPropertyScopeGlobal) == 1
        }
    }

    private func audioInputDevices() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &dataSize) == noErr else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }
        return ids.filter { hasInputStreams($0) }
    }

    private func hasInputStreams(_ device: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain)
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &dataSize) == noErr else {
            return false
        }
        return dataSize > 0
    }

    private func deviceUInt32(_ device: AudioObjectID,
                              selector: AudioObjectPropertySelector,
                              scope: AudioObjectPropertyScope) -> UInt32 {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &dataSize, &value) == noErr else {
            return 0
        }
        return value
    }

    // MARK: - Camera (CoreMediaIO)

    private func isCameraActive() -> Bool {
        cameraDevices().contains { device in
            cmioUInt32(device, selector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)) == 1
        }
    }

    private func cameraDevices() -> [CMIOObjectID] {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        let system = CMIOObjectID(kCMIOObjectSystemObject)

        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &dataSize) == noErr else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<CMIOObjectID>.size
        var ids = [CMIOObjectID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, dataSize, &used, &ids) == noErr else {
            return []
        }
        return ids
    }

    private func cmioUInt32(_ device: CMIOObjectID,
                            selector: CMIOObjectPropertySelector) -> UInt32 {
        var address = CMIOObjectPropertyAddress(
            mSelector: selector,
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var value: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(device, &address, 0, nil, dataSize, &used, &value) == noErr else {
            return 0
        }
        return value
    }
}
