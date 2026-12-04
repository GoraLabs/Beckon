import Foundation
import Observation
import os

/// The one place with call-back logic. It lists the favourites with their
/// state, starts a call-back with a time limit and one retry, applies the
/// device's audio route once it connects, keeps the state current from the
/// system's connect and disconnect notifications, and works out what the menu
/// bar icon shows.
///
/// It talks to Bluetooth only through `BluetoothService`, to the sound
/// settings only through `AudioRouter` and to storage only through
/// `PreferencesStore`, so it is tested with fakes.
@MainActor
@Observable
public final class CallBackCoordinator {
    /// The state of one favourite, as the menu shows it.
    public enum State: Hashable, Sendable {
        case notConnected
        case connecting
        case connected
        case failed(ConnectFailure)
    }

    /// What the menu bar icon shows.
    public enum IconState: Hashable, Sendable {
        case idle
        case connecting
        case connected
        case failed
    }

    public struct Favourite: Hashable, Sendable, Identifiable {
        public let device: BluetoothDevice
        public let state: State
        public let isPrimary: Bool
        /// Set when the last call-back connected the device but could not
        /// change the sound settings as asked.
        public let routingFailure: AudioRoutingFailure?
        public var id: BluetoothDeviceID { device.id }

        public init(device: BluetoothDevice, state: State, isPrimary: Bool, routingFailure: AudioRoutingFailure? = nil) {
            self.device = device
            self.state = state
            self.isPrimary = isPrimary
            self.routingFailure = routingFailure
        }

        /// The plain failure message for the menu, or nil when nothing failed.
        public var failureMessage: String? {
            guard case .failed(let failure) = state else { return nil }
            return CallBackCoordinator.message(for: failure, deviceName: device.name)
        }

        /// The plain message for a sound settings change that did not happen.
        public var routingMessage: String? {
            guard state == .connected, let routingFailure else { return nil }
            return CallBackCoordinator.message(for: routingFailure, deviceName: device.name)
        }
    }

    /// Paired favourites, primary first, then in the order they were added.
    public private(set) var favourites: [Favourite] = []
    /// Every paired device of any class, by name, for choosing favourites.
    /// Only headphones can be called back; other devices show their state.
    public private(set) var pairedDevices: [BluetoothDevice] = []
    public private(set) var iconState: IconState = .idle
    /// Every favourite, paired or not, as stored. Kept here so views observe it.
    public private(set) var favouriteIDs: [BluetoothDeviceID] = []
    public var primary: BluetoothDeviceID? { store.primary }
    /// What each device does with the sound settings after a call-back. Kept
    /// here so views observe it.
    public private(set) var audioRoutes: [BluetoothDeviceID: AudioRoute] = [:]

    /// The longest Beckon waits for one try before giving up on it. The
    /// Bluetooth service has its own 30 s limit and normally answers first; this
    /// is the backstop if it does not. On the development Mac a headphone that
    /// did connect took about 27 s, so a shorter limit would report a failure
    /// just before the success.
    public static let defaultTimeout: Duration = .seconds(35)

    private enum Attempt: Hashable {
        case connecting
        case failed(ConnectFailure)
    }

    private let service: any BluetoothService
    private let store: any PreferencesStore
    private let router: AudioRouter?
    private let timeout: Duration
    private let sleep: @MainActor (Duration) async -> Void
    private var paired: [BluetoothDevice] = []
    private var attempts: [BluetoothDeviceID: Attempt] = [:]
    private var pending: [BluetoothDeviceID: PendingAttempt] = [:]
    private var routingFailures: [BluetoothDeviceID: AudioRoutingFailure] = [:]
    @ObservationIgnored
    private let logger = Logger(subsystem: "com.goralabs.Beckon", category: "callback")

    public init(
        service: any BluetoothService,
        store: any PreferencesStore,
        router: AudioRouter? = nil,
        timeout: Duration = CallBackCoordinator.defaultTimeout,
        sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.service = service
        self.store = store
        self.router = router
        self.timeout = timeout
        self.sleep = sleep
    }

    /// Loads the devices and starts listening for connects and disconnects.
    public func start() {
        service.observeConnections { [weak self] change in
            self?.handle(change)
        }
        router?.start()
        refresh()
    }

    /// Reloads the paired devices and rebuilds the favourites.
    public func refresh() {
        paired = service.pairedDevices()
        rebuild()
    }

    // MARK: Call-back

    /// Calls a favourite back to this Mac. A connected device, or one already
    /// connecting, is left alone. Anything that is not a headphone is refused
    /// before the Bluetooth service is asked. Once the device connects, its
    /// audio route is applied before it shows as connected.
    public func callBack(_ id: BluetoothDeviceID) async {
        guard let device = paired.first(where: { $0.id == id }) else { return }
        guard !device.isConnected, attempts[id] != .connecting else { return }
        if let refusal = ConnectPolicy.refusal(for: device) {
            logger.notice("call-back refused: \(String(describing: refusal), privacy: .public)")
            attempts[id] = .failed(refusal)
            rebuild()
            return
        }

        attempts[id] = .connecting
        routingFailures[id] = nil
        rebuild()

        var outcome = await tryOnce(id)
        if case .failed(let failure) = outcome, failure.isWorthRetrying {
            logger.notice("call-back retrying after: \(String(describing: failure), privacy: .public)")
            outcome = await tryOnce(id)
        }

        switch outcome {
        case .connected, .alreadyConnected:
            let route = store.audioRoutes[id] ?? .off
            if route != .off, let router {
                routingFailures[id] = await router.route(id, route)
            }
            attempts[id] = nil
        case .failed(let failure):
            logger.notice("call-back failed: \(String(describing: failure), privacy: .public)")
            attempts[id] = .failed(failure)
        }
        refresh()
    }

    /// One try: ends with the service's answer, a connect notification for the
    /// device, or the time limit, whichever comes first.
    private func tryOnce(_ id: BluetoothDeviceID) async -> ConnectOutcome {
        let attempt = PendingAttempt()
        pending[id] = attempt
        let service = self.service
        Task { attempt.resolve(await service.connect(id)) }
        let sleep = self.sleep
        let limit = timeout
        let timer = Task {
            await sleep(limit)
            guard !Task.isCancelled else { return }
            attempt.resolve(.failed(.timedOut))
        }
        let outcome = await attempt.outcome()
        timer.cancel()
        if pending[id] === attempt { pending[id] = nil }
        return outcome
    }

    private func handle(_ change: ConnectionChange) {
        if change.isConnected {
            // Connected from anywhere: an old failure no longer applies, and a
            // try in progress has its answer.
            if case .failed = attempts[change.id] { attempts[change.id] = nil }
            pending[change.id]?.resolve(.alreadyConnected)
        } else {
            routingFailures[change.id] = nil
        }
        refresh()
    }

    // MARK: Favourites

    public func isFavourite(_ id: BluetoothDeviceID) -> Bool {
        favouriteIDs.contains(id)
    }

    /// Adds the device to the favourites, or removes it. Removing the primary
    /// also clears the primary.
    public func toggleFavourite(_ id: BluetoothDeviceID) {
        if let index = store.favourites.firstIndex(of: id) {
            store.favourites.remove(at: index)
            if store.primary == id { store.primary = nil }
            store.audioRoutes[id] = nil
        } else {
            store.favourites.append(id)
        }
        rebuild()
    }

    /// Makes a favourite the primary device, or clears the primary with nil.
    public func setPrimary(_ id: BluetoothDeviceID?) {
        guard id.map(store.favourites.contains) ?? true else { return }
        store.primary = id
        rebuild()
    }

    /// What the device does with the sound settings after a call-back.
    public func audioRoute(for id: BluetoothDeviceID) -> AudioRoute {
        audioRoutes[id] ?? .off
    }

    /// Sets what a favourite headphone does with the sound settings after a call-back.
    public func setAudioRoute(_ route: AudioRoute, for id: BluetoothDeviceID) {
        guard store.favourites.contains(id) else { return }
        store.audioRoutes[id] = route == .off ? nil : route
        rebuild()
    }

    // MARK: State

    private func rebuild() {
        let primary = store.primary
        favouriteIDs = store.favourites
        audioRoutes = store.audioRoutes
        var order = favouriteIDs
        if let primary, let index = order.firstIndex(of: primary) {
            order.insert(order.remove(at: index), at: 0)
        }
        favourites = order.compactMap { id in
            guard let device = paired.first(where: { $0.id == id }) else { return nil }
            return Favourite(
                device: device,
                state: state(of: device),
                isPrimary: id == primary,
                routingFailure: routingFailures[id]
            )
        }
        pairedDevices = paired
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        iconState = Self.iconState(for: favourites.map(\.state))
    }

    private func state(of device: BluetoothDevice) -> State {
        switch attempts[device.id] {
        case .connecting:
            .connecting
        case .failed(let failure) where !device.isConnected:
            .failed(failure)
        default:
            device.isConnected ? .connected : .notConnected
        }
    }

    nonisolated static func iconState(for states: [State]) -> IconState {
        if states.contains(.connecting) { return .connecting }
        if states.contains(where: { if case .failed = $0 { true } else { false } }) { return .failed }
        if states.contains(.connected) { return .connected }
        return .idle
    }

    /// The plain message the menu shows for a failed call-back.
    public nonisolated static func message(for failure: ConnectFailure, deviceName: String) -> String {
        switch failure {
        case .notPaired:
            "\(deviceName) is no longer paired with this Mac."
        case .notAHeadphone:
            "Beckon only connects headphones."
        case .unreachable, .timedOut, .system:
            "Could not reach \(deviceName). Are they in range and out of the case?"
        }
    }

    /// The plain message the menu shows when a device connected but the sound
    /// settings could not be changed as asked.
    public nonisolated static func message(for failure: AudioRoutingFailure, deviceName: String) -> String {
        switch failure {
        case .didNotAppear(let sides) where sides.count > 1:
            "\(deviceName) connected, but macOS did not offer it for sound. Sound settings were not changed."
        case .didNotAppear(let sides) where sides.contains(.input):
            "\(deviceName) connected, but its microphone did not appear. The input was not changed."
        case .didNotAppear:
            "\(deviceName) connected, but its sound output did not appear. The output was not changed."
        case .refused(.input, _):
            "\(deviceName) connected, but macOS did not let Beckon make it the input."
        case .refused(.output, _):
            "\(deviceName) connected, but macOS did not let Beckon make it the output."
        }
    }
}

/// The answer to one try. The first `resolve` wins; later ones are ignored.
@MainActor
private final class PendingAttempt {
    private var result: ConnectOutcome?
    private var continuation: CheckedContinuation<ConnectOutcome, Never>?

    func resolve(_ outcome: ConnectOutcome) {
        guard result == nil else { return }
        result = outcome
        continuation?.resume(returning: outcome)
        continuation = nil
    }

    func outcome() async -> ConnectOutcome {
        if let result { return result }
        return await withCheckedContinuation { continuation = $0 }
    }
}
