import AppKit
import KeyMapperApp
import KeyMapperCore
import SwiftUI

/// Settings window.
struct SettingsView: View {
    /// What is being recorded.
    private enum RecordTarget: Equatable {
        case defaultKey
        case app(String)
    }

    @Bindable var model: AppModel
    let openLog: () -> Void
    let openPermissions: () -> Void
    let openAbout: () -> Void
    @State private var recording: RecordTarget?
    @State private var selectedRule: String?
    @State private var showAddSheet = false
    @State private var language = AppLanguage.current
    @State private var showRestartAlert = false

    var body: some View {
        Form {
            Section("Key to send when AirPods are pressed") {
                HStack {
                    Text("Default").frame(width: 170, alignment: .leading)
                    keyLabel(for: .defaultKey, combo: model.settings.action, placeholder: nil)
                    Spacer()
                    recorder(for: .defaultKey)
                    Button("Clear") { model.settings.action = nil }
                }
                Text("When set to None, nothing is sent.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Per-app keys") {
                Text("While an app listed here is frontmost, its key is sent instead of the default.")
                    .font(.caption).foregroundStyle(.secondary)
                appRuleList
            }

            Section("Other") {
                HStack {
                    Text("Language")
                    Spacer()
                    Picker("Language", selection: $language) {
                        Text("Automatic").tag(AppLanguage.automatic)
                        Text("Japanese").tag(AppLanguage.japanese)
                        Text("English").tag(AppLanguage.english)
                    }
                    .pickerStyle(.radioGroup)
                    .horizontalRadioGroupLayout()
                    .labelsHidden()
                    .fixedSize()
                }
                .onChange(of: language) { _, newValue in
                    AppLanguage.set(newValue)
                    showRestartAlert = AppLanguage.needsRestart(for: newValue)
                }
                .alert("Restart the app to change the language?", isPresented: $showRestartAlert) {
                    Button("Restart Now") { AppLanguage.relaunch() }
                    Button("Later", role: .cancel) {}
                } message: {
                    Text("The new language is used the next time the app starts.")
                }
                Toggle("Play a sound when a key is sent", isOn: $model.settings.feedbackSound)
                Toggle("Launch at login", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
                HStack {
                    Button("Open Log…", action: openLog)
                    Button("Check Permissions…", action: openPermissions)
                    Button("About AirPods Key Mapper", action: openAbout)
                }
            }

            if let error = model.lastError {
                Section { Text(error).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showAddSheet) {
            AddAppRuleSheet(
                excludedBundleIDs: Set(model.settings.appRules.map(\.bundleID)),
                defaultKey: model.settings.action
            ) { bundleID, combo in
                model.settings.setAppAction(combo, bundleID: bundleID)
                selectedRule = bundleID
            }
        }
        .frame(minWidth: 600, minHeight: 400)
    }

    /// Shows an assigned key. `placeholder` is shown when no key is set; if nil, "None" is shown.
    private func keyLabel(for target: RecordTarget, combo: KeyCombo?, placeholder: String?) -> some View {
        Group {
            if recording == target {
                Text("Press a key… (Esc to cancel)").foregroundStyle(Color.accentColor)
            } else if combo == nil, let placeholder {
                Text(placeholder).foregroundStyle(.secondary)
            } else {
                Text(KeyComboFormatter.displayString(combo))
            }
        }
        .font(.system(.body, design: .monospaced))
    }

    private func recorder(for target: RecordTarget) -> some View {
        KeyRecorderButton(isRecording: Binding(
            get: { recording == target },
            set: { recording = $0 ? target : nil }
        )) { combo in
            switch target {
            case .defaultKey: model.settings.action = combo
            case .app(let bundleID): model.settings.setAppAction(combo, bundleID: bundleID)
            }
        }
    }

    /// Per-app keys as a list with add (+) and remove (−) buttons below it.
    private var appRuleList: some View {
        VStack(spacing: 0) {
            if model.settings.appRules.isEmpty {
                Text("No apps added")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                ForEach(model.settings.appRules) { rule in
                    appRuleRow(rule)
                    if rule.bundleID != model.settings.appRules.last?.bundleID { Divider() }
                }
            }
            Divider()
            HStack(spacing: 0) {
                Button { showAddSheet = true } label: {
                    Image(systemName: "plus").frame(width: 24, height: 20)
                }
                .help("Add App")
                Divider().frame(height: 14)
                Button {
                    model.settings.appRules.removeAll { $0.bundleID == selectedRule }
                    selectedRule = nil
                } label: {
                    Image(systemName: "minus").frame(width: 24, height: 20)
                }
                .help("Remove App")
                .disabled(selectedRule == nil)
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(2)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
    }

    private func appRuleRow(_ rule: AppKeyRule) -> some View {
        HStack {
            Image(nsImage: AppCatalog.icon(forBundleID: rule.bundleID, size: 24))
            VStack(alignment: .leading) {
                Text(appName(for: rule.bundleID) ?? rule.bundleID)
                Text(rule.bundleID).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            keyLabel(for: .app(rule.bundleID), combo: rule.action,
                     placeholder: String(localized: "Default (\(KeyComboFormatter.displayString(model.settings.action)))"))
            recorder(for: .app(rule.bundleID))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(selectedRule == rule.bundleID ? Color.accentColor.opacity(0.25) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { selectedRule = rule.bundleID }
    }

    private func appName(for bundleID: String) -> String? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map(AppCatalog.displayName(of:))
    }
}

/// Key recorder. While recording, captures the next keyDown as a KeyCombo.
struct KeyRecorderButton: View {
    @Binding var isRecording: Bool
    let onRecord: (KeyCombo) -> Void
    @State private var monitor: Any?

    var body: some View {
        Button(isRecording ? LocalizedStringKey("Cancel") : LocalizedStringKey("Record")) {
            isRecording ? stop() : start()
        }
        .onChange(of: isRecording) { _, recording in
            if !recording { removeMonitor() }
        }
        .onDisappear { removeMonitor() }
    }

    private func start() {
        isRecording = true
        removeMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection([.command, .shift, .option, .control])
            // Esc without modifiers cancels.
            if event.keyCode == 0x35 && mods.isEmpty {
                stop()
                return nil
            }
            var raw: UInt64 = 0
            if mods.contains(.command) { raw |= KeyCombo.maskCommand }
            if mods.contains(.shift) { raw |= KeyCombo.maskShift }
            if mods.contains(.option) { raw |= KeyCombo.maskAlternate }
            if mods.contains(.control) { raw |= KeyCombo.maskControl }
            onRecord(KeyCombo(keyCode: event.keyCode, modifiers: raw, label: event.charactersIgnoringModifiers))
            stop()
            return nil
        }
    }

    private func stop() {
        removeMonitor()
        isRecording = false
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

#if DEBUG
#Preview("Settings") {
    SettingsView(model: .preview(), openLog: {}, openPermissions: {}, openAbout: {})
        .frame(width: 600, height: 540)
}

#Preview("Settings – no per-app keys, error") {
    SettingsView(model: .preview(settings: Settings(), error: "Could not change the login item: example"),
                 openLog: {}, openPermissions: {}, openAbout: {})
        .frame(width: 600, height: 540)
}
#endif
