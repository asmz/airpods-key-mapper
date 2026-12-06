import AppKit
import KeyMapperCore
import SwiftUI

/// An application that can be given its own key.
struct InstalledApp: Identifiable, Hashable, Sendable {
    let bundleID: String
    let name: String
    let path: String
    var id: String { bundleID }
}

/// Lists installed and running applications.
enum AppCatalog {
    /// Installed apps in the usual application folders plus running regular apps, sorted by name.
    @MainActor
    static func apps() async -> [InstalledApp] {
        var found = await Task.detached { scanApplicationFolders() }.value
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let id = app.bundleIdentifier, let url = app.bundleURL, found[id] == nil else { continue }
            found[id] = InstalledApp(bundleID: id, name: app.localizedName ?? displayName(of: url), path: url.path)
        }
        return found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private nonisolated static func scanApplicationFolders() -> [String: InstalledApp] {
        let fm = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            fm.homeDirectoryForCurrentUser.appending(path: "Applications"),
        ]
        var found: [String: InstalledApp] = [:]
        for root in roots {
            guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: nil,
                                             options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { continue }
            while let url = walker.nextObject() as? URL {
                // Apps sit at the top level or in a subfolder such as Utilities or "Chrome Apps".
                if walker.level > 2 { walker.skipDescendants(); continue }
                guard url.pathExtension == "app",
                      let id = Bundle(url: url)?.bundleIdentifier,
                      found[id] == nil else { continue }
                found[id] = InstalledApp(bundleID: id, name: displayName(of: url), path: url.path)
            }
        }
        return found
    }

    nonisolated static func displayName(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// The app's icon at the given size, or a generic app icon if it is not installed.
    @MainActor
    static func icon(forBundleID bundleID: String, size: CGFloat) -> NSImage {
        icon(atPath: NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.path, size: size)
    }

    @MainActor
    static func icon(atPath path: String?, size: CGFloat) -> NSImage {
        let source = path.map { NSWorkspace.shared.icon(forFile: $0) } ?? NSWorkspace.shared.icon(for: .application)
        let image = source.copy() as! NSImage
        image.size = NSSize(width: size, height: size)
        return image
    }
}

/// Sheet for adding a per-app key: choose an application and record its key.
struct AddAppRuleSheet: View {
    /// Bundle IDs that already have a key; they are not offered again.
    let excludedBundleIDs: Set<String>
    let defaultKey: KeyCombo?
    let onAdd: (String, KeyCombo?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var apps: [InstalledApp] = []
    @State private var selection: String?
    @State private var combo: KeyCombo?
    @State private var isRecording = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker("Application", selection: $selection) {
                    Text("Choose…").tag(String?.none)
                    Divider()
                    ForEach(apps.filter { !excludedBundleIDs.contains($0.bundleID) }) { app in
                        Label {
                            Text(app.name)
                        } icon: {
                            Image(nsImage: AppCatalog.icon(atPath: app.path, size: 16))
                        }
                        .tag(String?.some(app.bundleID))
                    }
                }
                HStack {
                    Text("Key to send")
                    Spacer()
                    Group {
                        if isRecording {
                            Text("Press a key… (Esc to cancel)").foregroundStyle(Color.accentColor)
                        } else if let combo {
                            Text(KeyComboFormatter.string(for: combo))
                        } else {
                            Text("Default (\(KeyComboFormatter.displayString(defaultKey)))").foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(.body, design: .monospaced))
                    KeyRecorderButton(isRecording: $isRecording) { combo = $0 }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Done") {
                    if let selection { onAdd(selection, combo) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selection == nil)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 480)
        .task { apps = await AppCatalog.apps() }
    }
}

#if DEBUG
#Preview("Add app") {
    AddAppRuleSheet(excludedBundleIDs: [], defaultKey: Settings.previewSample.action) { _, _ in }
}
#endif
