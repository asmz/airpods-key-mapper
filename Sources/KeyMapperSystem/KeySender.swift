import AppKit
import CoreGraphics
import KeyMapperApp
import KeyMapperCore

/// Sends an assigned key with CGEvent.post.
@MainActor
public final class KeySender: KeySending {
    public init() {}

    public func send(_ combo: KeyCombo) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: false)
        else { return }

        let modifierMask = CGEventFlags(rawValue: KeyCombo.modifierMask)
        var extra = CGEventFlags(rawValue: combo.modifiers & KeyCombo.modifierMask)
        // Match a real keyboard: arrow keys carry NumericPad + Fn, function keys and similar carry Fn.
        if KeyComboFormatter.isArrowKey(combo.keyCode) { extra.insert(.maskNumericPad) }
        if KeyComboFormatter.isFunctionFlagKey(combo.keyCode) { extra.insert(.maskSecondaryFn) }

        for event in [down, up] {
            // Use only the assigned modifiers, ignoring physically held ones (avoids stuck modifiers).
            event.flags = event.flags.subtracting(modifierMask).union(extra)
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
