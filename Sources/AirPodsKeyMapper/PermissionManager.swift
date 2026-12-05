import AppKit
import ApplicationServices
import CoreGraphics

/// Checks and requests Accessibility access (required to send key events), and opens its settings pane.
enum PermissionManager {
    static var accessibilityGranted: Bool { CGPreflightPostEventAccess() || AXIsProcessTrusted() }

    /// Shows the system prompt (only when undetermined).
    static func requestAccessibility() {
        _ = CGRequestPostEventAccess()
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @MainActor
    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}
