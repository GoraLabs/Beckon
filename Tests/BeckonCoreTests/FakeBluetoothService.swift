@testable import BeckonCore

@MainActor
final class FakeBluetoothService: BluetoothService {
    var devices: [BluetoothDevice]
    var outcome: ConnectOutcome
    private(set) var connectCalls: [BluetoothDeviceID] = []

    init(devices: [BluetoothDevice], outcome: ConnectOutcome = .connected(after: .seconds(2))) {
        self.devices = devices
        self.outcome = outcome
    }

    func pairedDevices() -> [BluetoothDevice] { devices }

    func connect(_ id: BluetoothDeviceID) async -> ConnectOutcome {
        connectCalls.append(id)
        if let refusal = ConnectPolicy.refusal(for: devices.first(where: { $0.id == id })) {
            return .failed(refusal)
        }
        if case .connected = outcome {
            devices = devices.map {
                $0.id == id ? BluetoothDevice(id: $0.id, name: $0.name, deviceClass: $0.deviceClass, isConnected: true) : $0
            }
        }
        return outcome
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
