import KeyMapperCore
import SwiftUI

/// Menu bar menu.
struct MenuContent: View {
    @Bindable var model: AppModel
    let windows: WindowManager

    var body: some View {
        Text("Status: \(model.status.label)")
        if model.nowPlayingActive {
            Text("AirPods presses: accepting")
        } else {
            Text("AirPods presses: not accepting")
        }
        // Whether another player has taken the presses cannot be detected, so the button is always shown.
        Button("Take Back AirPods Control") { model.reacquireNowPlaying() }
        if model.muteGestureCapturing {
            Text("In-call presses: watching")
        }
        if let error = model.lastError {
            Text(error)
        }
        Divider()
        Button("Settings…") { windows.showSettings() }
        Divider()
        Button("Quit") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
