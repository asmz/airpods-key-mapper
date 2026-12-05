import AppKit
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

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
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
