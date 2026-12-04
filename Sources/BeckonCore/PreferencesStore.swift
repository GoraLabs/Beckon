import Foundation

/// Persists the user's choices: the favourite devices, in the order they were
/// added, the primary device, and the recorded hotkeys. The real store uses `UserDefaults`; tests use
/// an in-memory one.
@MainActor
public protocol PreferencesStore: AnyObject {
    var favourites: [BluetoothDeviceID] { get set }
    var primary: BluetoothDeviceID? { get set }
    var hotkeys: [HotkeyTarget: Hotkey] { get set }
}

/// `PreferencesStore` backed by `UserDefaults`. The stored identifiers are
/// Bluetooth addresses: they stay on this Mac and are never logged.
@MainActor
public final class UserDefaultsPreferencesStore: PreferencesStore {
    private enum Key {
        static let favourites = "favourites"
        static let primary = "primary"
        static let hotkeys = "hotkeys"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var favourites: [BluetoothDeviceID] {
        get { (defaults.stringArray(forKey: Key.favourites) ?? []).map(BluetoothDeviceID.init) }
        set { defaults.set(newValue.map(\.rawValue), forKey: Key.favourites) }
    }

    public var primary: BluetoothDeviceID? {
        get { defaults.string(forKey: Key.primary).map(BluetoothDeviceID.init) }
        set { defaults.set(newValue?.rawValue, forKey: Key.primary) }
    }

    /// Stored as JSON keyed "primary" or "device:" followed by the identifier.
    public var hotkeys: [HotkeyTarget: Hotkey] {
        get {
            guard let data = defaults.data(forKey: Key.hotkeys),
                  let stored = try? JSONDecoder().decode([String: Hotkey].self, from: data)
            else { return [:] }
            return Dictionary(stored.compactMap { key, hotkey in
                Self.target(forKey: key).map { ($0, hotkey) }
            }, uniquingKeysWith: { first, _ in first })
        }
        set {
            let stored = Dictionary(newValue.map { (Self.key(for: $0.key), $0.value) }, uniquingKeysWith: { first, _ in first })
            defaults.set(try? JSONEncoder().encode(stored), forKey: Key.hotkeys)
        }
    }

    private static let devicePrefix = "device:"

    static func key(for target: HotkeyTarget) -> String {
        switch target {
        case .primary: "primary"
        case .device(let id): devicePrefix + id.rawValue
        }
    }

    static func target(forKey key: String) -> HotkeyTarget? {
        if key == "primary" { return .primary }
        guard key.hasPrefix(devicePrefix) else { return nil }
        return .device(BluetoothDeviceID(String(key.dropFirst(devicePrefix.count))))
    }
}
