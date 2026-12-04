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

    /// True when trying again could help: the device may simply not have answered.
    public var isWorthRetrying: Bool {
        switch self {
        case .notPaired, .notAHeadphone: false
        case .unreachable, .timedOut, .system: true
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

    /// Starts reporting connects and disconnects of paired devices, including
    /// ones made outside Beckon. Reading only: observing never changes a device.
    /// The handler runs on the main actor.
    func observeConnections(_ onChange: @escaping @MainActor (ConnectionChange) -> Void)
}

/// A paired device connected or disconnected.
public struct ConnectionChange: Hashable, Sendable {
    public let id: BluetoothDeviceID
    public let isConnected: Bool

    public init(id: BluetoothDeviceID, isConnected: Bool) {
        self.id = id
        self.isConnected = isConnected
    }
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
