import AppKit
import KeyMapperApp

extension AppStatus {
    /// Menu bar icon.
    public var icon: NSImage {
        switch self {
        case .active:
            return MenuBarIcon.image
        case .permissionMissing:
            return NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: label) ?? MenuBarIcon.image
        }
    }
}
