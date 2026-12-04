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

        logger.notice("connect start: \(snapshot.deviceClass.logDescription, privacy: .public)")
        let clock = ContinuousClock()
        let start = clock.now
        let attempt = ConnectionAttempt(device: device, pageTimeout: pageTimeout, timeLimit: timeLimit)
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

    private static func snapshot(_ device: IOBluetoothDevice) -> BluetoothDevice? {
        guard let address = device.addressString else { return nil }
        return BluetoothDevice(
            id: BluetoothDeviceID(address),
            name: device.nameOrAddress ?? "Unnamed device",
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
    private let pageTimeout: BluetoothHCIPageTimeout
    private let timeLimit: Duration
    private var continuation: CheckedContinuation<Result<Void, ConnectFailure>, Never>?
    private var timer: Task<Void, Never>?
    /// Called once IOBluetooth has called back, or will never call back.
    var onSystemCallback: (() -> Void)?

    init(device: IOBluetoothDevice, pageTimeout: BluetoothHCIPageTimeout, timeLimit: Duration) {
        self.device = device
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
