import Observation

/// Keeps the recorded hotkeys registered and turns a press into a call-back.
///
/// One hotkey may call back whichever favourite is the primary, and each
/// favourite may have its own. No hotkey is set by default (decision 12). A
/// hotkey that cannot be registered keeps its reason in `failures`, so the
/// settings window and the menu can say so.
@MainActor
@Observable
public final class HotkeyController {
    /// The recorded hotkeys, for favourites and the primary only.
    public private(set) var hotkeys: [HotkeyTarget: Hotkey] = [:]
    /// Why a saved hotkey is not working, per target.
    public private(set) var failures: [HotkeyTarget: HotkeyFailure] = [:]
    /// Why the last shortcut recorded for a target was not saved. Cleared by
    /// the next change; the saved hotkey, if any, keeps working.
    public private(set) var refusals: [HotkeyTarget: HotkeyFailure] = [:]

    private let service: any HotkeyService
    private let store: any PreferencesStore
    private let callBack: @MainActor (BluetoothDeviceID) -> Void
    private var isPaused = false

    public init(
        service: any HotkeyService,
        store: any PreferencesStore,
        callBack: @escaping @MainActor (BluetoothDeviceID) -> Void
    ) {
        self.service = service
        self.store = store
        self.callBack = callBack
    }

    /// Registers the stored hotkeys and starts listening for presses.
    public func start() {
        service.setPressHandler { [weak self] target in
            self?.pressed(target)
        }
        apply()
    }

    /// Records a hotkey for the target, or clears it with nil. A hotkey Beckon
    /// already uses for another target is refused and not saved.
    public func set(_ hotkey: Hotkey?, for target: HotkeyTarget) {
        var bindings = store.hotkeys
        if let hotkey {
            if !hotkey.isAllowed {
                refusals = [target: .needsModifier]
                return
            }
            if let other = bindings.first(where: { $0.key != target && $0.value == hotkey })?.key {
                refusals = [target: .usedByBeckon(other)]
                return
            }
        }
        bindings[target] = hotkey
        store.hotkeys = bindings
        apply()
    }

    /// Call after the favourites change: a removed favourite loses its hotkey.
    public func favouritesChanged() {
        apply()
    }

    /// Stops every hotkey while a new one is being recorded, so pressing an
    /// existing shortcut records it instead of starting a call-back.
    public func pause() {
        isPaused = true
        apply()
    }

    public func resume() {
        isPaused = false
        apply()
    }

    private func apply() {
        service.unregisterAll()

        let favourites = store.favourites
        var bindings = store.hotkeys
        let stale = bindings.keys.filter { target in
            if case .device(let id) = target { !favourites.contains(id) } else { false }
        }
        if !stale.isEmpty {
            stale.forEach { bindings.removeValue(forKey: $0) }
            store.hotkeys = bindings
        }
        hotkeys = bindings
        failures = [:]
        refusals = [:]
        guard !isPaused else { return }

        // Primary first, then favourites in the order they were added, so the
        // same hotkey always wins the same way.
        let order = [HotkeyTarget.primary] + favourites.map(HotkeyTarget.device)
        var used: [Hotkey: HotkeyTarget] = [:]
        for target in order {
            guard let hotkey = bindings[target] else { continue }
            if let other = used[hotkey] {
                failures[target] = .usedByBeckon(other)
                continue
            }
            if let failure = service.register(hotkey, for: target) {
                failures[target] = failure
            } else {
                used[hotkey] = target
            }
        }
    }

    private func pressed(_ target: HotkeyTarget) {
        switch target {
        case .primary:
            if let primary = store.primary { callBack(primary) }
        case .device(let id):
            callBack(id)
        }
    }
}
