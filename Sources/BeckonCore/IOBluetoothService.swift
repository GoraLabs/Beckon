import Foundation
import IOBluetooth
import os

/// `BluetoothService` backed by the system IOBluetooth framework.
///
/// Connecting uses the asynchronous `openConnection(_:withPageTimeout:authenticationRequired:)`,
/// which reports back through `connectionComplete(_:status:)`. A separate time
/// limit guards against the callback never arriving, so an attempt cannot hang.
@MainActor
public final class IOBluetoothService: BluetoothService {
    /// Page timeout in baseband slots of 0.625 ms. 0x2000 slots is about 5.1 s,
    /// the Bluetooth default. On macOS 27 the system did not appear to honour it:
    /// an unreachable headphone reported failure after about 16 s.
    private let pageTimeout: BluetoothHCIPageTimeout
    /// Safety net in case the system never calls back. Longer than the system's
    /// own failure, so the system's reason is normally the one shown.
    private let timeLimit: Duration
    /// Attempts the system may still call back. IOBluetooth may message the
    /// target after Beckon has given up on it, so the target stays alive until then.
    private var pending: Set<ConnectionAttempt> = []
    private let logger = Logger(subsystem: "com.goralabs.Beckon", category: "bluetooth")
    private var observer: ConnectionObserver?

    public init(pageTimeout: BluetoothHCIPageTimeout = 0x2000, timeLimit: Duration = .seconds(30)) {
        self.pageTimeout = pageTimeout
        self.timeLimit = timeLimit
    }

    public func pairedDevices() -> [BluetoothDevice] {
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return devices.compactMap(Self.snapshot)
    }

    public func connect(_ id: BluetoothDeviceID) async -> ConnectOutcome {
        let device = IOBluetoothDevice(addressString: id.rawValue)
        let snapshot = device.flatMap { $0.isPaired() ? Self.snapshot($0) : nil }
        if let refusal = ConnectPolicy.refusal(for: snapshot) {
            logger.notice("connect refused: \(String(describing: refusal), privacy: .public)")
            return .failed(refusal)
        }
        guard let device, let snapshot else { return .failed(.notPaired) }

        if device.isConnected() {
            return .alreadyConnected
        }

        // IOBluetooth has no way to cancel a page. If the system has not answered
        // an earlier request for this device yet, do not stack a second one on it;
        // a connect notification reports it if the earlier one succeeds. A request
        // the system never answers stops blocking new ones after twice the limit.
        let now = ContinuousClock.now
        if pending.contains(where: { $0.address == id.rawValue && now - $0.started < timeLimit * 2 }) {
            logger.notice("connect skipped: an earlier request is still with the system")
            return .failed(.timedOut)
        }

        logger.notice("connect start: \(snapshot.deviceClass.logDescription, privacy: .public)")
        let clock = ContinuousClock()
        let start = clock.now
        let attempt = ConnectionAttempt(device: device, address: id.rawValue, pageTimeout: pageTimeout, timeLimit: timeLimit)
        pending.insert(attempt)
        attempt.onSystemCallback = { [weak self, weak attempt] in
            guard let attempt else { return }
            self?.pending.remove(attempt)
        }
        let result = await attempt.run()
        let elapsed = clock.now - start

        switch result {
        case .success:
            logger.notice("connect done after \(elapsed.description, privacy: .public)")
            return .connected(after: elapsed)
        case .failure(let failure):
            logger.notice("connect failed after \(elapsed.description, privacy: .public): \(String(describing: failure), privacy: .public)")
            return .failed(failure)
        }
    }

    public func observeConnections(_ onChange: @escaping @MainActor (ConnectionChange) -> Void) {
        guard observer == nil else { return }
        let observer = ConnectionObserver(onChange: onChange)
        self.observer = observer
        observer.start()
    }

    private static func snapshot(_ device: IOBluetoothDevice) -> BluetoothDevice? {
        guard let address = device.addressString else { return nil }
        return BluetoothDevice(
            id: BluetoothDeviceID(address),
            // Never fall back to the address: it is private and would show in the interface.
            name: device.name ?? "Unnamed device",
            deviceClass: BluetoothDeviceClass(major: device.deviceClassMajor, minor: device.deviceClassMinor),
            isConnected: device.isConnected()
        )
    }
}

/// One asynchronous connection attempt. Resumes exactly once: on the system
/// callback, on an immediate error, or when the time limit passes.
@MainActor
private final class ConnectionAttempt: NSObject {
    private let device: IOBluetoothDevice
    let address: String
    let started = ContinuousClock.now
    private let pageTimeout: BluetoothHCIPageTimeout
    private let timeLimit: Duration
    private var continuation: CheckedContinuation<Result<Void, ConnectFailure>, Never>?
    private var timer: Task<Void, Never>?
    /// Called once IOBluetooth has called back, or will never call back.
    var onSystemCallback: (() -> Void)?

    init(device: IOBluetoothDevice, address: String, pageTimeout: BluetoothHCIPageTimeout, timeLimit: Duration) {
        self.device = device
        self.address = address
        self.pageTimeout = pageTimeout
        self.timeLimit = timeLimit
    }

    func run() async -> Result<Void, ConnectFailure> {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            let status = device.openConnection(self, withPageTimeout: pageTimeout, authenticationRequired: false)
            guard status == kIOReturnSuccess else {
                finish(Self.result(for: status))
                systemDone()
                return
            }
            let limit = timeLimit
            timer = Task { [weak self] in
                try? await Task.sleep(for: limit)
                guard !Task.isCancelled else { return }
                self?.finish(.failure(.timedOut))
            }
        }
    }

    /// Called by IOBluetooth when the connection attempt completes. Observed on
    /// the main run loop, but the queue is not documented, so hop to the main actor.
    @objc(connectionComplete:status:)
    nonisolated func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        Task { @MainActor in
            self.finish(Self.result(for: status))
            self.systemDone()
        }
    }

    private func systemDone() {
        let callback = onSystemCallback
        onSystemCallback = nil
        callback?()
    }

    private func finish(_ result: Result<Void, ConnectFailure>) {
        timer?.cancel()
        timer = nil
        continuation?.resume(returning: result)
        continuation = nil
    }

    private static func result(for status: IOReturn) -> Result<Void, ConnectFailure> {
        switch Int(status) {
        case Int(kIOReturnSuccess):
            .success(())
        case Int(kBluetoothHCIErrorPageTimeout), Int(kBluetoothHCIErrorConnectionTimeout), Int(kBluetoothHCIErrorHostTimeout):
            .failure(.unreachable)
        default:
            .failure(.system(status: status))
        }
    }
}

/// Turns IOBluetooth's connect and disconnect notifications into
/// `ConnectionChange` values. Only registers for notifications; it never
/// opens or closes a connection, so it is safe for every device class.
@MainActor
private final class ConnectionObserver: NSObject {
    private let onChange: @MainActor (ConnectionChange) -> Void
    private var connectNotification: IOBluetoothUserNotification?
    /// One disconnect notification per connected device, keyed by address.
    private var disconnectNotifications: [String: IOBluetoothUserNotification] = [:]

    init(onChange: @escaping @MainActor (ConnectionChange) -> Void) {
        self.onChange = onChange
    }

    func start() {
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(deviceConnected(_:device:))
        )
        // The connect notification is documented for new connections only, so
        // watch the devices that are already connected for their disconnect.
        for device in (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? [] where device.isConnected() {
            watchDisconnect(of: device)
        }
    }

    // The queue these arrive on is not documented. Only the address crosses to
    // the main actor, which looks the device up again and reads its state there.
    @objc(deviceConnected:device:)
    nonisolated func deviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard let address = device.addressString else { return }
        Task { @MainActor in self.changed(address) }
    }

    @objc(deviceDisconnected:device:)
    nonisolated func deviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard let address = device.addressString else { return }
        Task { @MainActor in self.changed(address) }
    }

    /// Reports the device's current state, so a notification that arrives late
    /// cannot report a connection that has already dropped.
    private func changed(_ address: String) {
        guard let device = IOBluetoothDevice(addressString: address) else { return }
        let isConnected = device.isConnected()
        if isConnected {
            watchDisconnect(of: device)
        } else {
            disconnectNotifications.removeValue(forKey: address)?.unregister()
        }
        onChange(ConnectionChange(id: BluetoothDeviceID(address), isConnected: isConnected))
    }

    private func watchDisconnect(of device: IOBluetoothDevice) {
        guard let address = device.addressString, disconnectNotifications[address] == nil else { return }
        disconnectNotifications[address] = device.register(
            forDisconnectNotification: self,
            selector: #selector(deviceDisconnected(_:device:))
        )
    }
}
