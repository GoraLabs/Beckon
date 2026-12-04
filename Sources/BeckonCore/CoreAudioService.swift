import CoreAudio
import Foundation

/// `AudioService` backed by Core Audio's hardware properties: the system
/// object's device list (`kAudioHardwarePropertyDevices`) and its default
/// input and output devices (`kAudioHardwarePropertyDefaultInputDevice`,
/// `kAudioHardwarePropertyDefaultOutputDevice`). Changes arrive through
/// `AudioObjectAddPropertyListenerBlock` on the main queue.
@MainActor
public final class CoreAudioService: AudioService {
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private var onChange: (@MainActor () -> Void)?
    private var deviceListListener: AudioObjectPropertyListenerBlock?
    /// Stream listeners on Bluetooth devices, whose input or output can be
    /// published after the device itself.
    private var streamListeners: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]

    public init() {}

    public func devices() -> [AudioDevice] {
        Self.deviceIDs().map { id in
            let transport: UInt32 = Self.value(id, kAudioDevicePropertyTransportType) ?? 0
            return AudioDevice(
                id: id,
                uid: Self.uid(id) ?? "",
                isBluetooth: transport == kAudioDeviceTransportTypeBluetooth
                    || transport == kAudioDeviceTransportTypeBluetoothLE,
                hasInput: Self.streamCount(id, kAudioObjectPropertyScopeInput) > 0,
                hasOutput: Self.streamCount(id, kAudioObjectPropertyScopeOutput) > 0
            )
        }
    }

    public func observeDevices(_ onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        guard deviceListListener == nil else { return }
        let listener = makeListener()
        var address = Self.address(kAudioHardwarePropertyDevices)
        if AudioObjectAddPropertyListenerBlock(Self.system, &address, .main, listener) == noErr {
            deviceListListener = listener
        }
        updateStreamListeners()
    }

    public func setDefault(_ device: AudioDevice.ID, for side: AudioSide) -> Int32 {
        var address = Self.address(side == .input
            ? kAudioHardwarePropertyDefaultInputDevice
            : kAudioHardwarePropertyDefaultOutputDevice)
        var value = AudioDeviceID(device)
        return AudioObjectSetPropertyData(Self.system, &address, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &value)
    }

    // MARK: Listening

    /// Core Audio calls the block on the main queue, as asked for when it is registered.
    private func makeListener() -> AudioObjectPropertyListenerBlock {
        { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.changed()
            }
        }
    }

    private func changed() {
        updateStreamListeners()
        onChange?()
    }

    private func updateStreamListeners() {
        let bluetooth = Set(devices().filter(\.isBluetooth).map(\.id))
        for (id, listener) in streamListeners where !bluetooth.contains(id) {
            var address = Self.address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeWildcard)
            // The device may already be gone; nothing to do if this fails.
            _ = AudioObjectRemovePropertyListenerBlock(id, &address, .main, listener)
            streamListeners[id] = nil
        }
        for id in bluetooth where streamListeners[id] == nil {
            let listener = makeListener()
            var address = Self.address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeWildcard)
            if AudioObjectAddPropertyListenerBlock(id, &address, .main, listener) == noErr {
                streamListeners[id] = listener
            }
        }
    }

    // MARK: Reading properties

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func deviceIDs() -> [AudioObjectID] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func value(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func uid(_ id: AudioObjectID) -> String? {
        var address = address(kAudioDevicePropertyDeviceUID)
        var uid: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &uid) == noErr else { return nil }
        return uid?.takeRetainedValue() as String?
    }

    private static func streamCount(_ id: AudioObjectID, _ scope: AudioObjectPropertyScope) -> Int {
        var address = address(kAudioDevicePropertyStreams, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr else { return 0 }
        return Int(size) / MemoryLayout<AudioStreamID>.size
    }
}
