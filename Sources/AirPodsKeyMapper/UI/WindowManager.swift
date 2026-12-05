import AppKit
import SwiftUI

/// Minimal window management for an LSUIElement app (Settings / Log / Permissions).
@MainActor
final class WindowManager {
    private let model: AppModel
    private var windows: [String: NSWindow] = [:]

    init(model: AppModel) {
        self.model = model
    }

    func showSettings() {
        show(id: "settings", title: String(localized: "Settings"), size: NSSize(width: 600, height: 540)) {
            SettingsView(
                model: self.model,
                openLog: { [weak self] in self?.showLog() },
                openPermissions: { [weak self] in self?.showPermissions() },
                openAbout: { [weak self] in self?.showAbout() }
            )
        }
    }

    /// The standard About panel (icon, name, version and copyright from Info.plist).
    func showAbout() {
        NSApp.activate()
        // CFBundleVersion equals the short version, so hide the "(build)" suffix.
        NSApp.orderFrontStandardAboutPanel(options: [.version: ""])
    }

    func showLog() {
        show(id: "log", title: String(localized: "Log"), size: NSSize(width: 1100, height: 520)) {
            LogView(model: self.model, logger: self.model.logger)
        }
    }

    func showPermissions() {
        show(id: "permissions", title: String(localized: "Permissions"), size: NSSize(width: 520, height: 280)) {
            PermissionView(model: self.model)
        }
    }

    private func show<V: View>(id: String, title: String, size: NSSize, content: () -> V) {
        if let window = windows[id] {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.isReleasedWhenClosed = false
        let hostingView = NSHostingView(rootView: content())
        window.contentView = hostingView
        // Grow the window to fit the content if it is larger than the requested size.
        let fitting = hostingView.fittingSize
        window.setContentSize(NSSize(width: max(size.width, fitting.width), height: max(size.height, fitting.height)))
        window.center()
        windows[id] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
