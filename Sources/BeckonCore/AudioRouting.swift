import Foundation
import os

/// The input or output side of the Mac's sound settings.
public enum AudioSide: String, Hashable, Sendable, CaseIterable {
    case input
    case output
}

/// What Beckon does with the Mac's sound settings after it calls a device back.
/// Set per device in the settings window; off unless the user turns it on.
public enum AudioRoute: String, Hashable, Sendable, CaseIterable {
    case off
    case output
    case input
    case both

    public var sides: [AudioSide] {
        switch self {
        case .off: []
        case .output: [.output]
        case .input: [.input]
        case .both: [.input, .output]
        }
    }
}

/// A snapshot of one Core Audio device. The UID of a Bluetooth audio device
/// holds the device's Bluetooth address, which is private: never log it.
public struct AudioDevice: Hashable, Sendable, Identifiable {
    public let id: UInt32
    public let uid: String
    public let isBluetooth: Bool
    public let hasInput: Bool
    public let hasOutput: Bool

    public init(id: UInt32, uid: String, isBluetooth: Bool, hasInput: Bool, hasOutput: Bool) {
        self.id = id
        self.uid = uid
        self.isBluetooth = isBluetooth
        self.hasInput = hasInput
        self.hasOutput = hasOutput
    }

    public func has(_ side: AudioSide) -> Bool {
        switch side {
        case .input: hasInput
        case .output: hasOutput
        }
    }

    /// True when this is the audio device of the given paired Bluetooth device.
    /// On macOS 27 a Bluetooth headphone appears as `<address>:input` and
    /// `<address>:output`, with the address written as IOBluetooth writes it.
    /// The comparison ignores case and separators.
    public func belongs(to id: BluetoothDeviceID) -> Bool {
        guard isBluetooth, let address = uid.split(separator: ":").first else { return false }
        let wanted = Self.hexDigits(id.rawValue)
        return wanted.count == 12 && Self.hexDigits(address) == wanted
    }

    private static func hexDigits(_ text: some StringProtocol) -> String {
        String(text.lowercased().filter(\.isHexDigit))
    }
}

/// Lists the Mac's audio devices and changes its default input and output.
/// The real implementation wraps Core Audio; tests use a fake.
@MainActor
public protocol AudioService: AnyObject {
    /// Every audio device the system offers now.
    func devices() -> [AudioDevice]

    /// Starts reporting changes to the device list, and to the streams of
    /// Bluetooth devices, which can appear after the device itself. Reading
    /// only. The handler runs on the main actor.
    func observeDevices(_ onChange: @escaping @MainActor () -> Void)

    /// Makes the device the system's default for one side. Returns the
    /// system's status: 0 for success.
    func setDefault(_ device: AudioDevice.ID, for side: AudioSide) -> Int32
}

/// Why the sound settings were not changed as asked, after a device connected.
public enum AudioRoutingFailure: Hashable, Sendable {
    /// The system did not offer the device for these sides within the time limit.
    case didNotAppear(Set<AudioSide>)
    /// The system refused to make the device its default for this side.
    case refused(AudioSide, status: Int32)
}

/// Makes a connected Bluetooth device the default input, output or both. The
/// audio device can appear some time after the Bluetooth connection, so it
/// waits for it, driven by the system's device list notifications, up to a
/// time limit. Nothing polls.
@MainActor
public final class AudioRouter {
    /// How long Beckon waits for the audio device after the connection.
    public static let defaultTimeout: Duration = .seconds(10)

    private let service: any AudioService
    private let timeout: Duration
    private let sleep: @MainActor (Duration) async -> Void
    private var waiters: [Waiter] = []
    private var isObserving = false
    private let logger = Logger(subsystem: "com.goralabs.Beckon", category: "audio")

    public init(
        service: any AudioService,
        timeout: Duration = AudioRouter.defaultTimeout,
        sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.service = service
        self.timeout = timeout
        self.sleep = sleep
    }

    /// Starts listening for device changes. Safe to call more than once.
    public func start() {
        guard !isObserving else { return }
        isObserving = true
        service.observeDevices { [weak self] in self?.devicesChanged() }
    }

    /// Applies the route for a device that has just connected. Returns nil when
    /// every side asked for was changed.
    public func route(_ id: BluetoothDeviceID, _ route: AudioRoute) async -> AudioRoutingFailure? {
        let sides = route.sides
        guard !sides.isEmpty else { return nil }
        start()

        var found = matches(for: id)
        if !sides.allSatisfy({ found[$0] != nil }) {
            logger.notice("audio routing: waiting for the audio device")
            found = await waitForDevices(id, sides: Set(sides))
        }

        let missing = Set(sides.filter { found[$0] == nil })
        var refusal: AudioRoutingFailure?
        for side in sides {
            guard let device = found[side] else { continue }
            let status = service.setDefault(device.id, for: side)
            if status == 0 {
                logger.notice("audio routing: default \(side.rawValue, privacy: .public) set")
            } else {
                logger.notice("audio routing: default \(side.rawValue, privacy: .public) refused, status \(status, privacy: .public)")
                refusal = refusal ?? .refused(side, status: status)
            }
        }
        if !missing.isEmpty {
            logger.notice("audio routing: no audio device for \(missing.map(\.rawValue).sorted().joined(separator: ", "), privacy: .public)")
            return .didNotAppear(missing)
        }
        return refusal
    }

    /// The device's audio devices for each side, as the system offers them now.
    private func matches(for id: BluetoothDeviceID) -> [AudioSide: AudioDevice] {
        var found: [AudioSide: AudioDevice] = [:]
        for device in service.devices() where device.belongs(to: id) {
            for side in AudioSide.allCases where device.has(side) && found[side] == nil {
                found[side] = device
            }
        }
        return found
    }

    private func waitForDevices(_ id: BluetoothDeviceID, sides: Set<AudioSide>) async -> [AudioSide: AudioDevice] {
        let waiter = Waiter(id: id, sides: sides)
        waiters.append(waiter)
        let sleep = self.sleep
        let limit = timeout
        let timer = Task { [weak self] in
            await sleep(limit)
            guard !Task.isCancelled, let self else { return }
            waiter.finish(self.matches(for: id))
        }
        let found = await waiter.result()
        timer.cancel()
        waiters.removeAll { $0 === waiter }
        return found
    }

    private func devicesChanged() {
        for waiter in waiters {
            let found = matches(for: waiter.id)
            if waiter.sides.allSatisfy({ found[$0] != nil }) {
                waiter.finish(found)
            }
        }
    }
}

/// One wait for a device's audio devices. The first `finish` wins.
@MainActor
private final class Waiter {
    let id: BluetoothDeviceID
    let sides: Set<AudioSide>
    private var found: [AudioSide: AudioDevice]?
    private var continuation: CheckedContinuation<[AudioSide: AudioDevice], Never>?

    init(id: BluetoothDeviceID, sides: Set<AudioSide>) {
        self.id = id
        self.sides = sides
    }

    func finish(_ found: [AudioSide: AudioDevice]) {
        guard self.found == nil else { return }
        self.found = found
        continuation?.resume(returning: found)
        continuation = nil
    }

    func result() async -> [AudioSide: AudioDevice] {
        if let found { return found }
        return await withCheckedContinuation { continuation = $0 }
    }
}
