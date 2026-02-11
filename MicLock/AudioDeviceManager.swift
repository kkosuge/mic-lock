import Foundation
import CoreAudio
import AudioToolbox
import os.log

struct AudioDevice: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
    let uid: String
}

// MARK: - C Listener Callback

private func defaultInputDeviceListenerProc(
    _ objectID: AudioObjectID,
    _ numberAddresses: UInt32,
    _ addresses: UnsafePointer<AudioObjectPropertyAddress>,
    _ clientData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let clientData = clientData else { return noErr }
    let manager = Unmanaged<AudioDeviceManager>.fromOpaque(clientData).takeUnretainedValue()
    DispatchQueue.main.async {
        manager.handleDefaultInputDeviceChanged()
    }
    return noErr
}

private func deviceListListenerProc(
    _ objectID: AudioObjectID,
    _ numberAddresses: UInt32,
    _ addresses: UnsafePointer<AudioObjectPropertyAddress>,
    _ clientData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let clientData = clientData else { return noErr }
    let manager = Unmanaged<AudioDeviceManager>.fromOpaque(clientData).takeUnretainedValue()
    DispatchQueue.main.async {
        manager.refreshDevices()
    }
    return noErr
}

// MARK: - AudioDeviceManager

final class AudioDeviceManager: ObservableObject {
    @Published var inputDevices: [AudioDevice] = []
    @Published var currentDeviceID: AudioDeviceID?
    @Published var isLocked: Bool = false
    @Published var lockedDeviceID: AudioDeviceID?
    @Published var lockedDeviceName: String?

    var onDeviceRestored: (() -> Void)?

    private var isMonitoring = false
    private var selfPtr: UnsafeMutableRawPointer?

    init() {
        selfPtr = Unmanaged.passUnretained(self).toOpaque()
        refreshDevices()
        currentDeviceID = getDefaultInputDevice()
        startMonitoring()
    }

    deinit {
        stopMonitoring()
    }

    // MARK: - Device Enumeration

    func refreshDevices() {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize
        )
        guard status == noErr else { return }

        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: deviceCount)

        status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &deviceIDs
        )
        guard status == noErr else { return }

        var devices: [AudioDevice] = []
        for deviceID in deviceIDs {
            if hasInputStreams(deviceID: deviceID),
               let name = getDeviceName(deviceID: deviceID),
               let uid = getDeviceUID(deviceID: deviceID) {
                devices.append(AudioDevice(id: deviceID, name: name, uid: uid))
            }
        }

        inputDevices = devices
        currentDeviceID = getDefaultInputDevice()
    }

    // MARK: - Default Input Device

    func getDefaultInputDevice() -> AudioDeviceID? {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var deviceID: AudioDeviceID = kAudioObjectUnknown
        var dataSize = UInt32(MemoryLayout<AudioDeviceID>.size)

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &deviceID
        )

        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    @discardableResult
    func setDefaultInputDevice(_ deviceID: AudioDeviceID) -> Bool {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var mutableDeviceID = deviceID
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &mutableDeviceID
        )

        if status == noErr {
            currentDeviceID = deviceID
        }
        return status == noErr
    }

    // MARK: - Monitoring

    func startMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true

        var defaultInputAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        AudioObjectAddPropertyListener(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultInputAddress,
            defaultInputDeviceListenerProc,
            selfPtr
        )

        var devicesAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        AudioObjectAddPropertyListener(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddress,
            deviceListListenerProc,
            selfPtr
        )
    }

    func stopMonitoring() {
        guard isMonitoring else { return }
        isMonitoring = false

        var defaultInputAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        AudioObjectRemovePropertyListener(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultInputAddress,
            defaultInputDeviceListenerProc,
            selfPtr
        )

        var devicesAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        AudioObjectRemovePropertyListener(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddress,
            deviceListListenerProc,
            selfPtr
        )
    }

    // MARK: - Lock Control

    func toggleLock() {
        if isLocked {
            unlock()
        } else if let deviceID = currentDeviceID {
            lockDevice(deviceID)
        }
    }

    func lockDevice(_ deviceID: AudioDeviceID) {
        lockedDeviceID = deviceID
        lockedDeviceName = inputDevices.first(where: { $0.id == deviceID })?.name
            ?? getDeviceName(deviceID: deviceID)
        isLocked = true

        if currentDeviceID != deviceID {
            setDefaultInputDevice(deviceID)
        }
    }

    func unlock() {
        isLocked = false
        lockedDeviceID = nil
        lockedDeviceName = nil
    }

    // MARK: - Listener Handler

    func handleDefaultInputDeviceChanged() {
        let newDeviceID = getDefaultInputDevice()
        currentDeviceID = newDeviceID

        guard isLocked,
              let lockedID = lockedDeviceID,
              let newID = newDeviceID,
              newID != lockedID else { return }

        // Check the locked device still exists
        let deviceExists = inputDevices.contains(where: { $0.id == lockedID })
        if !deviceExists {
            refreshDevices()
            if !inputDevices.contains(where: { $0.id == lockedID }) {
                unlock()
                return
            }
        }

        if setDefaultInputDevice(lockedID) {
            sendRestoredNotification()
            onDeviceRestored?()
        }
    }

    // MARK: - Notification

    private static let logger = Logger(subsystem: "com.kkosuge.mic-lock", category: "AudioDeviceManager")

    @Published var lastRestoredMessage: String?

    private func sendRestoredNotification() {
        let message = "マイク入力を「\(lockedDeviceName ?? "不明")」に戻しました"
        Self.logger.info("\(message)")
        lastRestoredMessage = message
        AudioServicesPlaySystemSound(1007)

        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.lastRestoredMessage = nil
        }
    }

    // MARK: - Helpers

    private func hasInputStreams(deviceID: AudioDeviceID) -> Bool {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(
            deviceID,
            &propertyAddress,
            0,
            nil,
            &dataSize
        )

        return status == noErr && dataSize > 0
    }

    private func getDeviceName(deviceID: AudioDeviceID) -> String? {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var name: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)

        let status = AudioObjectGetPropertyData(
            deviceID,
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &name
        )

        guard status == noErr, let cfName = name?.takeUnretainedValue() else { return nil }
        return cfName as String
    }

    private func getDeviceUID(deviceID: AudioDeviceID) -> String? {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var uid: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)

        let status = AudioObjectGetPropertyData(
            deviceID,
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &uid
        )

        guard status == noErr, let cfUID = uid?.takeUnretainedValue() else { return nil }
        return cfUID as String
    }
}
