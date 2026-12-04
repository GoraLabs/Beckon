@testable import BeckonCore

/// An audio service with a device list the test controls. It never touches
/// the Mac's real sound settings.
@MainActor
final class FakeAudioService: AudioService {
    var current: [AudioDevice]
    /// The status `setDefault` returns for each side; 0 unless set.
    var statuses: [AudioSide: Int32] = [:]
    private(set) var defaults: [AudioSide: AudioDevice.ID] = [:]
    private(set) var setCalls: [AudioSide] = []
    private(set) var observerCount = 0
    /// How many times the device list was read.
    private(set) var reads = 0
    private var onChange: (@MainActor () -> Void)?

    init(devices: [AudioDevice] = [], defaults: [AudioSide: AudioDevice.ID] = [:]) {
        current = devices
        self.defaults = defaults
    }

    func devices() -> [AudioDevice] {
        reads += 1
        return current
    }

    func observeDevices(_ onChange: @escaping @MainActor () -> Void) {
        observerCount += 1
        self.onChange = onChange
    }

    func setDefault(_ device: AudioDevice.ID, for side: AudioSide) -> Int32 {
        setCalls.append(side)
        let status = statuses[side] ?? 0
        if status == 0 { defaults[side] = device }
        return status
    }

    /// Adds devices as the system would when a headphone's audio appears.
    func publish(_ devices: [AudioDevice]) {
        current += devices
        onChange?()
    }
}

enum AudioFixtures {
    /// Placeholder addresses, not real devices.
    static let addressA = "0a-00-00-00-00-01"
    static let addressB = "0a-00-00-00-00-02"

    static let builtInMic = AudioDevice(id: 1, uid: "BuiltInMicrophoneDevice", isBluetooth: false, hasInput: true, hasOutput: false)
    static let builtInSpeakers = AudioDevice(id: 2, uid: "BuiltInSpeakerDevice", isBluetooth: false, hasInput: false, hasOutput: true)

    /// A headphone's audio, as macOS 27 publishes it: one device per side.
    static func input(_ address: String, id: UInt32) -> AudioDevice {
        AudioDevice(id: id, uid: address.uppercased() + ":input", isBluetooth: true, hasInput: true, hasOutput: false)
    }

    static func output(_ address: String, id: UInt32) -> AudioDevice {
        AudioDevice(id: id, uid: address.uppercased() + ":output", isBluetooth: true, hasInput: false, hasOutput: true)
    }
}
