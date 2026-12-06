import KeyMapperApp
import SwiftUI

/// Menu bar menu.
public struct MenuContent: View {
    @Bindable var model: AppModel
    let windows: WindowManager

    public init(model: AppModel, windows: WindowManager) {
        self.model = model
        self.windows = windows
    }

    public var body: some View {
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

#if DEBUG
// The menu bar shows this content as a native menu. In a live preview, click the button to open it as one.
#Preview("Menu") {
    let model = AppModel.preview()
    Menu("AirPods Key Mapper") {
        MenuContent(model: model, windows: WindowManager(model: model))
    }
    .fixedSize()
    .padding(40)
}

#Preview("Menu – in a call") {
    let model = AppModel.preview(inCall: true)
    Menu("AirPods Key Mapper") {
        MenuContent(model: model, windows: WindowManager(model: model))
    }
    .fixedSize()
    .padding(40)
}

#Preview("Menu – permission missing, error") {
    let model = AppModel.preview(accessibility: false, error: "Could not start accepting AirPods presses: example")
    Menu("AirPods Key Mapper") {
        MenuContent(model: model, windows: WindowManager(model: model))
    }
    .fixedSize()
    .padding(40)
}
#endif
