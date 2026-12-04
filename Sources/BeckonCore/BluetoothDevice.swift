/// Identifies a paired device. Holds the Bluetooth address, which is private:
/// never log it or show it anywhere public.
public struct BluetoothDeviceID: Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

/// The Bluetooth class of device, as major and minor class numbers from the
/// Bluetooth assigned numbers.
public struct BluetoothDeviceClass: Hashable, Sendable {
    public let major: UInt32
    public let minor: UInt32

    public init(major: UInt32, minor: UInt32) {
        self.major = major
        self.minor = minor
    }

    // Values from IOBluetooth's BluetoothAssignedNumbers.h.
    static let majorAudio: UInt32 = 0x04
    static let minorAudioHeadset: UInt32 = 0x01
    static let minorAudioHeadphones: UInt32 = 0x06

    /// True only for headphones and headsets. Beckon acts on these devices and
    /// nothing else; keyboards, mice, trackpads and every other class are read only.
    /// Hands-free (0x02) is left out on purpose: car kits and speakerphones use it too.
    public var isHeadphone: Bool {
        major == Self.majorAudio && [
            Self.minorAudioHeadset,
            Self.minorAudioHeadphones,
        ].contains(minor)
    }

    /// A short, non-identifying description for logs.
    public var logDescription: String {
        String(format: "major 0x%02X minor 0x%02X", major, minor)
    }
}

/// A snapshot of one paired device.
public struct BluetoothDevice: Hashable, Sendable, Identifiable {
    public let id: BluetoothDeviceID
    public let name: String
    public let deviceClass: BluetoothDeviceClass
    public let isConnected: Bool

    public init(id: BluetoothDeviceID, name: String, deviceClass: BluetoothDeviceClass, isConnected: Bool) {
        self.id = id
        self.name = name
        self.deviceClass = deviceClass
        self.isConnected = isConnected
    }

    public var isHeadphone: Bool { deviceClass.isHeadphone }
}
