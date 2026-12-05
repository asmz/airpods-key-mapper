import Foundation
import KeyMapperCore

extension KeyComboFormatter {
    /// Display string for an optional key; nil is shown as a localized "None".
    static func displayString(_ combo: KeyCombo?) -> String {
        guard let combo else { return String(localized: "None") }
        return string(for: combo)
    }
}
