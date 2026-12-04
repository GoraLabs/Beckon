/// Why a connection attempt did not succeed.
public enum ConnectFailure: Error, Hashable, Sendable {
    /// No paired device has this identifier.
    case notPaired
    /// The device is not a headphone, so Beckon refuses to touch it.
    case notAHeadphone
    /// The device did not answer: out of range, in its case or switched off.
    case unreachable
    /// No answer from the system within the time limit.
    case timedOut
    /// The system reported another error, with its raw status code.
    case system(status: Int32)

    /// A plain message for the menu.
    public var message: String {
        switch self {
        case .notPaired: "This device is no longer paired with this Mac."
        case .notAHeadphone: "Beckon only connects headphones."
        case .unreachable: "Could not reach it. Is it in range and out of the case?"
        case .timedOut: "No answer in time. Is it in range and out of the case?"
        case .system(let status): "Could not connect. Is it in range and out of the case? (error \(status))"
        }
    }
}

/// The result of asking the system to connect a device.
public enum ConnectOutcome: Hashable, Sendable {
    case connected(after: Duration)
    case alreadyConnected
    case failed(ConnectFailure)
}

/// Lists paired devices and connects them. The real implementation wraps
/// IOBluetooth; tests use a fake.
@MainActor
public protocol BluetoothService: AnyObject {
    /// Every device paired with this Mac, with its class and connected state.
    func pairedDevices() -> [BluetoothDevice]

    /// Opens a connection to a paired headphone. Implementations must refuse
    /// any device that is not a headphone (see `ConnectPolicy`).
    func connect(_ id: BluetoothDeviceID) async -> ConnectOutcome
}

/// The safety rule that decides whether Beckon may act on a device at all.
public enum ConnectPolicy {
    /// Returns the reason to refuse, or nil when the device may be connected.
    public static func refusal(for device: BluetoothDevice?) -> ConnectFailure? {
        guard let device else { return .notPaired }
        guard device.isHeadphone else { return .notAHeadphone }
        return nil
    }
}
