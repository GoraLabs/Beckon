import Foundation

/// Persists the user's choices: the favourite devices, in the order they were
/// added, and the primary device. The real store uses `UserDefaults`; tests use
/// an in-memory one.
@MainActor
public protocol PreferencesStore: AnyObject {
    var favourites: [BluetoothDeviceID] { get set }
    var primary: BluetoothDeviceID? { get set }
}

/// `PreferencesStore` backed by `UserDefaults`. The stored identifiers are
/// Bluetooth addresses: they stay on this Mac and are never logged.
@MainActor
public final class UserDefaultsPreferencesStore: PreferencesStore {
    private enum Key {
        static let favourites = "favourites"
        static let primary = "primary"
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
}
