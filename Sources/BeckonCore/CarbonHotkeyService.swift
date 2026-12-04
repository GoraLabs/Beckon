import Carbon.HIToolbox
import os

/// `HotkeyService` backed by Carbon's `RegisterEventHotKey`, which delivers
/// presses to the app even while another app is focused and needs no
/// Accessibility permission.
///
/// Hotkeys are registered with `kEventHotKeyExclusive`, so the system refuses a
/// shortcut another app has already claimed the same way. Shortcuts macOS keeps
/// for itself (the symbolic hot keys in Keyboard settings) are refused before
/// asking the system, because registering them would succeed but never fire.
@MainActor
public final class CarbonHotkeyService: HotkeyService {
    private var handlerRef: EventHandlerRef?
    private var registered: [HotkeyTarget: EventHotKeyRef] = [:]
    private var targets: [UInt32: HotkeyTarget] = [:]
    private var nextID: UInt32 = 1
    private var onPress: (@MainActor (HotkeyTarget) -> Void)?
    private let logger = Logger(subsystem: "com.goralabs.Beckon", category: "hotkeys")

    /// "BKON", the signature Beckon's hot key IDs carry.
    private static let signature: OSType = 0x424B_4F4E

    public init() {}

    public func setPressHandler(_ handler: @escaping @MainActor (HotkeyTarget) -> Void) {
        onPress = handler
    }

    public func register(_ hotkey: Hotkey, for target: HotkeyTarget) -> HotkeyFailure? {
        unregister(target)
        guard hotkey.isAllowed else { return .needsModifier }
        if Self.isReservedBySystem(hotkey) {
            logger.notice("hotkey refused: reserved by the system")
            return .reservedBySystem
        }
        let handlerStatus = installHandlerIfNeeded()
        guard handlerStatus == noErr else { return .system(status: handlerStatus) }

        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            hotkey.keyCode,
            hotkey.modifiers.rawValue,
            EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive),
            &ref
        )
        guard status == noErr, let ref else {
            logger.notice("hotkey refused: status \(status, privacy: .public)")
            return status == OSStatus(eventHotKeyExistsErr) ? .inUseByAnotherApp : .system(status: status)
        }
        registered[target] = ref
        targets[id] = target
        return nil
    }

    public func unregisterAll() {
        for target in Array(registered.keys) { unregister(target) }
    }

    private func unregister(_ target: HotkeyTarget) {
        guard let ref = registered.removeValue(forKey: target) else { return }
        UnregisterEventHotKey(ref)
        targets = targets.filter { $0.value != target }
    }

    fileprivate func pressed(_ id: UInt32) {
        guard let target = targets[id] else { return }
        onPress?(target)
    }

    private func installHandlerIfNeeded() -> OSStatus {
        guard handlerRef == nil else { return noErr }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyPressed,
            1,
            &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )
        if status != noErr {
            logger.error("hotkey handler not installed: status \(status, privacy: .public)")
        }
        return status
    }

    /// True when an enabled system shortcut in Keyboard settings uses the same
    /// key and modifiers.
    static func isReservedBySystem(_ hotkey: Hotkey) -> Bool {
        var array: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&array) == noErr,
              let entries = array?.takeRetainedValue() as? [[String: Any]]
        else { return false }
        return entries.contains { entry in
            guard (entry["kHISymbolicHotKeyEnabled"] as? Bool) == true,
                  let code = (entry["kHISymbolicHotKeyCode"] as? NSNumber)?.uint32Value,
                  let modifiers = (entry["kHISymbolicHotKeyModifiers"] as? NSNumber)?.uint32Value
            else { return false }
            return code == hotkey.keyCode
                && Hotkey.Modifiers(rawValue: modifiers).intersection(.all) == hotkey.modifiers
        }
    }
}

/// Carbon calls this on the main thread, from the application event loop.
private let hotKeyPressed: EventHandlerUPP = { _, event, userData in
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &id
    )
    guard status == noErr else { return status }
    let address = UInt(bitPattern: userData)
    MainActor.assumeIsolated {
        guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
        Unmanaged<CarbonHotkeyService>.fromOpaque(pointer).takeUnretainedValue().pressed(id.id)
    }
    return noErr
}

/// Names for keys, as the settings window shows them.
public enum KeyNames {
    private static let special: [UInt32: String] = [
        0x24: "↩", 0x30: "⇥", 0x31: "Space", 0x33: "⌫", 0x35: "⎋", 0x75: "⌦",
        0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
        0x73: "↖", 0x77: "↘", 0x74: "⇞", 0x79: "⇟", 0x4C: "⌤",
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5", 0x61: "F6",
        0x62: "F7", 0x64: "F8", 0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        0x69: "F13", 0x6B: "F14", 0x71: "F15", 0x6A: "F16", 0x40: "F17", 0x4F: "F18",
        0x50: "F19", 0x5A: "F20",
    ]

    /// The shortcut as menus show it, for example "⌃⌥B".
    @MainActor
    public static func display(_ hotkey: Hotkey) -> String {
        hotkey.modifiers.symbols + name(forKeyCode: hotkey.keyCode)
    }

    /// The key's name on the current keyboard layout, or a symbol for keys
    /// that type no character.
    @MainActor
    public static func name(forKeyCode keyCode: UInt32) -> String {
        if let name = special[keyCode] { return name }
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return "Key \(keyCode)" }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { buffer -> OSStatus in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(
                layout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeys,
                characters.count,
                &length,
                &characters
            )
        }
        guard status == noErr, length > 0 else { return "Key \(keyCode)" }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}
