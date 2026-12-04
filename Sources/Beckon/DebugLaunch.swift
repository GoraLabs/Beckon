#if DEBUG
import AppKit
import BeckonCore

/// Debug builds only. Lets an agent show the interface without the pointer,
/// the keyboard, or the owner's devices and settings:
///
/// - `BECKON_DEMO=1` uses placeholder headphones, keeps preferences in memory,
///   never touches Bluetooth and never changes the sound settings.
/// - `BECKON_OPEN_SETTINGS=1` opens the settings window at launch, behind the
///   other apps' windows and without taking focus, for a capture by window id.
enum DebugLaunch {
    static var isDemo: Bool { flag("BECKON_DEMO") }
    static var opensSettings: Bool { flag("BECKON_OPEN_SETTINGS") }

    private static func flag(_ name: String) -> Bool {
        ProcessInfo.processInfo.environment[name] == "1"
    }

    @MainActor
    static func demoServices() -> (any PreferencesStore, any BluetoothService, any AudioService) {
        let devices = [
            demoDevice("Headphones A", address: "0a-00-00-00-00-01", connected: true),
            demoDevice("Headphones B", address: "0a-00-00-00-00-02", connected: false),
            BluetoothDevice(
                id: BluetoothDeviceID("0a-00-00-00-00-03"), name: "Keyboard",
                deviceClass: BluetoothDeviceClass(major: 0x05, minor: 0x10), isConnected: true
            ),
        ]
        let store = DemoPreferencesStore()
        store.favourites = [devices[0].id, devices[1].id]
        store.primary = devices[1].id
        store.audioRoutes = [devices[1].id: .both]
        return (store, DemoBluetoothService(devices: devices), DemoAudioService())
    }

    private static func demoDevice(_ name: String, address: String, connected: Bool) -> BluetoothDevice {
        BluetoothDevice(
            id: BluetoothDeviceID(address), name: name,
            deviceClass: BluetoothDeviceClass(major: 0x04, minor: 0x06), isConnected: connected
        )
    }
}

@MainActor
private final class DemoPreferencesStore: PreferencesStore {
    var favourites: [BluetoothDeviceID] = []
    var primary: BluetoothDeviceID?
    var hotkeys: [HotkeyTarget: Hotkey] = [:]
    var audioRoutes: [BluetoothDeviceID: AudioRoute] = [:]
}

/// Placeholder devices. Connecting always fails as unreachable.
@MainActor
private final class DemoBluetoothService: BluetoothService {
    private let devices: [BluetoothDevice]

    init(devices: [BluetoothDevice]) { self.devices = devices }

    func pairedDevices() -> [BluetoothDevice] { devices }
    func connect(_ id: BluetoothDeviceID) async -> ConnectOutcome { .failed(.unreachable) }
    func observeConnections(_ onChange: @escaping @MainActor (ConnectionChange) -> Void) {}
}

/// No devices, and never changes a default.
@MainActor
private final class DemoAudioService: AudioService {
    func devices() -> [AudioDevice] { [] }
    func observeDevices(_ onChange: @escaping @MainActor () -> Void) {}
    func setDefault(_ device: AudioDevice.ID, for side: AudioSide) -> Int32 { -1 }
}
#endif
