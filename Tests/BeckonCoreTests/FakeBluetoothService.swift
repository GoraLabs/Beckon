@testable import BeckonCore

@MainActor
final class FakeBluetoothService: BluetoothService {
    /// What one `connect` call does.
    enum Behaviour {
        case answer(ConnectOutcome)
        /// Never answers until `answerHanging` is called, like a system that does not call back.
        case hang
    }

    var devices: [BluetoothDevice]
    /// Behaviours for successive calls; the last one repeats.
    var behaviours: [Behaviour]
    private(set) var connectCalls: [BluetoothDeviceID] = []
    private var onChange: (@MainActor (ConnectionChange) -> Void)?
    private var hanging: [CheckedContinuation<ConnectOutcome, Never>] = []

    init(devices: [BluetoothDevice], behaviours: [Behaviour] = [.answer(.connected(after: .seconds(2)))]) {
        self.devices = devices
        self.behaviours = behaviours
    }

    func pairedDevices() -> [BluetoothDevice] { devices }

    func connect(_ id: BluetoothDeviceID) async -> ConnectOutcome {
        let index = min(connectCalls.count, behaviours.count - 1)
        connectCalls.append(id)
        if let refusal = ConnectPolicy.refusal(for: devices.first(where: { $0.id == id })) {
            return .failed(refusal)
        }
        switch behaviours[index] {
        case .answer(let outcome):
            if case .connected = outcome { setConnected(id, true) }
            return outcome
        case .hang:
            return await withCheckedContinuation { hanging.append($0) }
        }
    }

    func observeConnections(_ onChange: @escaping @MainActor (ConnectionChange) -> Void) {
        self.onChange = onChange
    }

    /// Simulates a connect or disconnect made outside Beckon.
    func simulateChange(_ id: BluetoothDeviceID, connected: Bool) {
        setConnected(id, connected)
        onChange?(ConnectionChange(id: id, isConnected: connected))
    }

    /// Lets every hanging call return, so no continuation leaks.
    func answerHanging(_ outcome: ConnectOutcome) {
        let waiting = hanging
        hanging = []
        waiting.forEach { $0.resume(returning: outcome) }
    }

    private func setConnected(_ id: BluetoothDeviceID, _ connected: Bool) {
        devices = devices.map {
            $0.id == id ? BluetoothDevice(id: $0.id, name: $0.name, deviceClass: $0.deviceClass, isConnected: connected) : $0
        }
    }
}

@MainActor
final class InMemoryPreferencesStore: PreferencesStore {
    var favourites: [BluetoothDeviceID]
    var primary: BluetoothDeviceID?
    var hotkeys: [HotkeyTarget: Hotkey] = [:]
    var audioRoutes: [BluetoothDeviceID: AudioRoute] = [:]

    init(favourites: [BluetoothDeviceID] = [], primary: BluetoothDeviceID? = nil) {
        self.favourites = favourites
        self.primary = primary
    }
}

enum Fixtures {
    static let headphones = BluetoothDeviceClass(major: 0x04, minor: 0x06)
    static let headset = BluetoothDeviceClass(major: 0x04, minor: 0x01)
    static let speaker = BluetoothDeviceClass(major: 0x04, minor: 0x05)
    static let keyboard = BluetoothDeviceClass(major: 0x05, minor: 0x10)
    static let mouse = BluetoothDeviceClass(major: 0x05, minor: 0x20)
    static let phone = BluetoothDeviceClass(major: 0x02, minor: 0x03)

    static func device(_ name: String, _ deviceClass: BluetoothDeviceClass, connected: Bool = false) -> BluetoothDevice {
        BluetoothDevice(id: BluetoothDeviceID("id-\(name)"), name: name, deviceClass: deviceClass, isConnected: connected)
    }
}
