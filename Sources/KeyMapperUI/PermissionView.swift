import KeyMapperApp
import SwiftUI

/// Permissions window.
struct PermissionView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            accessibilityRow
            micRow
            Divider()
            HStack {
                Text("If a change is not reflected, click Refresh or restart the app.")
                    .font(.callout).foregroundStyle(.secondary)
                    .wrapping()
                Spacer()
                Button("Refresh") { model.refreshPermissions() }
            }
        }
        .padding(20)
        .frame(width: 520, alignment: .top)
    }

    private var micRow: some View {
        let granted = model.micGranted
        return HStack(alignment: .top) {
            Image(systemName: granted ? "checkmark.circle.fill" : "minus.circle.fill")
                .foregroundStyle(granted ? .green : .secondary)
                .font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Microphone (optional)").font(.headline)
                Text("Suppresses the \u{201C}AirPods can\u{2019}t control the microphone\u{201D} notification that appears each time you press AirPods during a call. Microphone input is opened only during calls, and no audio is recorded or sent.")
                    .font(.callout).foregroundStyle(.secondary)
                    .wrapping()
                Text("Keys are sent without this permission; macOS just shows the notification.")
                    .font(.callout).foregroundStyle(.secondary)
                    .wrapping()
            }
            Spacer()
            if !granted {
                Button("Allow") { model.requestMicPermission() }
            }
        }
    }

    private var accessibilityRow: some View {
        let granted = model.postGranted
        return HStack(alignment: .top) {
            Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(granted ? .green : .red)
                .font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Accessibility (required)").font(.headline)
                Text("Used to send the assigned key.").font(.callout).foregroundStyle(.secondary)
                    .wrapping()
            }
            Spacer()
            if !granted {
                VStack(alignment: .trailing) {
                    Button("Request Access") { model.requestAccessibility() }
                    Button("Open Settings") { model.openAccessibilitySettings() }
                }
            }
        }
    }
}

private extension Text {
    /// Wraps to the available width instead of truncating.
    func wrapping() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
#Preview("Permissions – missing") {
    PermissionView(model: .preview(accessibility: false))
}

#Preview("Permissions – all granted") {
    PermissionView(model: .preview(accessibility: true, microphone: true))
}
#endif
