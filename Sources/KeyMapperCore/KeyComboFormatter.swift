import Foundation

public enum KeyComboFormatter {
    /// Display names for special keys (kVK_* → symbol).
    static let specialKeys: [UInt16: String] = [
        0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
        0x24: "↩", 0x4C: "⌤", 0x30: "⇥", 0x31: "Space", 0x33: "⌫", 0x75: "⌦", 0x35: "⎋",
        0x73: "Home", 0x77: "End", 0x74: "PageUp", 0x79: "PageDown",
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5", 0x61: "F6",
        0x62: "F7", 0x64: "F8", 0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        0x69: "F13", 0x6B: "F14", 0x71: "F15",
    ]

    /// Arrow keys (a real keyboard sends them with NumericPad + Fn flags).
    public static func isArrowKey(_ keyCode: UInt16) -> Bool { (0x7B...0x7E).contains(keyCode) }

    /// Keys sent with the Fn flag: function keys, Home/End/PageUp/PageDown, forward delete, etc.
    public static func isFunctionFlagKey(_ keyCode: UInt16) -> Bool {
        if isArrowKey(keyCode) { return true }
        switch keyCode {
        case 0x73, 0x77, 0x74, 0x79, 0x75, 0x72: return true
        case 0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F, 0x69, 0x6B, 0x71: return true
        default: return false
        }
    }

    public static func string(for combo: KeyCombo) -> String {
        var s = ""
        if combo.modifiers & KeyCombo.maskControl != 0 { s += "⌃" }
        if combo.modifiers & KeyCombo.maskAlternate != 0 { s += "⌥" }
        if combo.modifiers & KeyCombo.maskShift != 0 { s += "⇧" }
        if combo.modifiers & KeyCombo.maskCommand != 0 { s += "⌘" }
        if let name = specialKeys[combo.keyCode] {
            s += name
        } else if let label = combo.label, !label.isEmpty,
                  label.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) {
            s += label.uppercased()
        } else {
            s += String(format: "key 0x%02X", combo.keyCode)
        }
        return s
    }
}
