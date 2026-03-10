import AppKit
import Carbon

struct HotkeyConfig: Equatable {
    var keyCode: UInt32
    var modifierFlags: UInt32
    var displayName: String

    static let `default` = HotkeyConfig(
        keyCode: 50,               // backtick (`)
        modifierFlags: UInt32(optionKey),
        displayName: "⌥ `"
    )

    // MARK: - Persistence

    private static let keyCodeKey = "hotkeyKeyCode"
    private static let modifierKey = "hotkeyModifier"
    private static let displayKey = "hotkeyDisplayName"

    static func load() -> HotkeyConfig {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: keyCodeKey) != nil else { return .default }
        return HotkeyConfig(
            keyCode: UInt32(defaults.integer(forKey: keyCodeKey)),
            modifierFlags: UInt32(defaults.integer(forKey: modifierKey)),
            displayName: defaults.string(forKey: displayKey) ?? Self.default.displayName
        )
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(Int(keyCode), forKey: Self.keyCodeKey)
        defaults.set(Int(modifierFlags), forKey: Self.modifierKey)
        defaults.set(displayName, forKey: Self.displayKey)
    }

    // MARK: - Key name mapping

    static func formatDisplayName(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("⌃") }
        if modifiers.contains(.option)  { parts.append("⌥") }
        if modifiers.contains(.shift)   { parts.append("⇧") }
        if modifiers.contains(.command) { parts.append("⌘") }
        parts.append(keyName(for: keyCode))
        return parts.joined(separator: " ")
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option)  { result |= UInt32(optionKey) }
        if flags.contains(.shift)   { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    static func nsModifierFlags(from carbonModifiers: UInt32) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbonModifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if carbonModifiers & UInt32(optionKey) != 0  { flags.insert(.option) }
        if carbonModifiers & UInt32(shiftKey) != 0   { flags.insert(.shift) }
        if carbonModifiers & UInt32(cmdKey) != 0     { flags.insert(.command) }
        return flags
    }

    private static func keyName(for keyCode: UInt16) -> String {
        let map: [UInt16: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
            37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\",
            43: ",", 44: "/", 45: "N", 46: "M", 47: ".",
            50: "`", 36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5",
            97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
            103: "F11", 111: "F12",
        ]
        return map[keyCode] ?? "Key\(keyCode)"
    }
}
