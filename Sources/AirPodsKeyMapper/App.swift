import AppKit
import KeyMapperApp
import KeyMapperSystem
import KeyMapperUI
import SwiftUI

@main
struct AirPodsKeyMapperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: appDelegate.model, windows: appDelegate.windows)
        } label: {
            Image(nsImage: appDelegate.model.status.icon)
        }
    }
}

/// Composition root: builds the app model from the real macOS services.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel(dependencies: .live())
    lazy var windows = WindowManager(model: model)

    func applicationWillTerminate(_ notification: Notification) {
        model.shutdown()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppLanguage.captureDisplayedLocalization()
        model.start()
        if !model.postGranted {
            windows.showPermissions()
        }
    }
}
