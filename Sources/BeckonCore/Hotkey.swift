/// A global keyboard shortcut: one key with modifiers.
///
/// The key is a virtual key code and the modifiers use the Carbon bit values,
/// so the pair can be handed to the system unchanged.
public struct Hotkey: Hashable, Codable, Sendable {
    public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        // Carbon's cmdKey, shiftKey, optionKey and controlKey (Events.h).
        public static let command = Modifiers(rawValue: 1 << 8)
        public static let shift = Modifiers(rawValue: 1 << 9)
        public static let option = Modifiers(rawValue: 1 << 11)
        public static let control = Modifiers(rawValue: 1 << 12)

        public static let all: Modifiers = [.command, .shift, .option, .control]

        /// The modifiers in the order macOS menus show them.
        public var symbols: String {
            var text = ""
            if contains(.control) { text += "⌃" }
            if contains(.option) { text += "⌥" }
            if contains(.shift) { text += "⇧" }
            if contains(.command) { text += "⌘" }
            return text
        }
    }

    public let keyCode: UInt32
    public let modifiers: Modifiers

    public init(keyCode: UInt32, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(.all)
    }

    /// Function keys F1 to F20, which may be used without a modifier.
    static let functionKeyCodes: Set<UInt32> = [
        0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D,
        0x67, 0x6F, 0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A,
    ]

    /// False when the shortcut would get in the way of typing: every key except
    /// a function key needs Command, Option or Control.
    public var isAllowed: Bool {
        !modifiers.isDisjoint(with: [.command, .option, .control]) || Self.functionKeyCodes.contains(keyCode)
    }
}

/// What a hotkey calls back: whichever device is the primary, or one favourite.
public enum HotkeyTarget: Hashable, Sendable {
    case primary
    case device(BluetoothDeviceID)
}

/// Why a hotkey could not be used.
public enum HotkeyFailure: Error, Hashable, Sendable {
    /// macOS uses this shortcut itself, for example for screenshots.
    case reservedBySystem
    /// Another app has already claimed this shortcut.
    case inUseByAnotherApp
    /// Beckon already uses this shortcut for another device.
    case usedByBeckon(HotkeyTarget)
    /// Needs Command, Option or Control.
    case needsModifier
    /// The system refused for another reason, with its status code.
    case system(status: Int32)

    /// The plain message the settings window and menu show.
    /// `otherName` names the device or role that already has the shortcut.
    public func message(otherName: String? = nil) -> String {
        switch self {
        case .reservedBySystem:
            "macOS already uses this shortcut. Choose another."
        case .inUseByAnotherApp:
            "Another app already uses this shortcut. Choose another."
        case .usedByBeckon:
            "Already used for \(otherName ?? "another device"). Choose another."
        case .needsModifier:
            "Use at least one of ⌘, ⌥ or ⌃."
        case .system(let status):
            "This shortcut could not be registered (error \(status)). Choose another."
        }
    }
}

/// Registers global hotkeys with the system and reports presses. The real
/// implementation uses Carbon hot keys, which need no Accessibility permission;
/// tests use a fake.
@MainActor
public protocol HotkeyService: AnyObject {
    /// Sets the handler that runs on the main actor when a registered hotkey is pressed.
    func setPressHandler(_ handler: @escaping @MainActor (HotkeyTarget) -> Void)
    /// Registers the hotkey for the target, replacing any hotkey the target had.
    /// Returns nil on success, or why it could not be registered.
    func register(_ hotkey: Hotkey, for target: HotkeyTarget) -> HotkeyFailure?
    /// Unregisters every hotkey.
    func unregisterAll()
}
