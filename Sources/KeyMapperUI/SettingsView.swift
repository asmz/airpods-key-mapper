import AppKit
import KeyMapperApp
import KeyMapperCore
import SwiftUI

/// Settings window.
struct SettingsView: View {
    /// What is being recorded.
    private enum RecordTarget: Equatable {
        case defaultKey(PressGesture)
        case app(String, PressGesture)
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
    @State private var defaultExpanded = true
    @State private var expandedApps: Set<String> = []

    /// Double and triple presses do not reach this app while another app is recording.
    private var inCall: Bool { model.muteGestureCapturing }
    private var multiPressOn: Bool { model.settings.multiPressEnabled }
    /// Whether double and triple presses can arrive now.
    private var multiPressUsable: Bool { multiPressOn && !inCall }

    var body: some View {
        Form {
            Section("Key to send when AirPods are pressed") {
                defaultRows
                VStack(alignment: .leading, spacing: 4) {
                    if multiPressOn && inCall {
                        Text("In a call: double and triple presses are unavailable now.")
                            .foregroundStyle(.orange)
                    }
                    Text("The Default row is for single presses. Double and triple presses do not work during calls.")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Use double and triple presses", isOn: $model.settings.multiPressEnabled)
                    Text("AirPods send double and triple presses only while audio is playing, so the app keeps playing silence to them while the display is on. This uses more AirPods battery.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Per-app keys") {
                Text("While a listed app is frontmost, its keys are sent instead of the default ones. Click › to set double and triple presses.")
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

    // MARK: - Default keys

    /// The Default row (single press), with the double and triple press rows below it.
    @ViewBuilder
    private var defaultRows: some View {
        HStack {
            DisclosureChevron(isExpanded: $defaultExpanded)
            Text("Default")
            Spacer()
            keyLabel(for: .defaultKey(.single), combo: model.settings.action, placeholder: nil)
            recorder(for: .defaultKey(.single))
            Button("Clear") { model.settings.action = nil }
        }
        if defaultExpanded {
            ForEach([PressGesture.double, .triple], id: \.self) { gesture in
                HStack {
                    multiPressLabel(gesture)
                    Spacer()
                    keyLabel(for: .defaultKey(gesture), combo: model.settings.action(for: gesture), placeholder: nil)
                        .opacity(multiPressUsable ? 1 : 0.5)
                    recorder(for: .defaultKey(gesture))
                    Button("Clear") { model.settings.setAction(nil, for: gesture) }
                }
                .padding(.leading, DisclosureChevron.indent)
            }
        }
    }

    /// "Double press · Not available in calls", greyed out while double and triple presses cannot arrive.
    private func multiPressLabel(_ gesture: PressGesture) -> some View {
        HStack(spacing: 4) {
            Text(gesture.label)
            Group {
                if !multiPressOn {
                    Text("· Off")
                } else if inCall {
                    Text("· Unavailable now (in a call)")
                } else {
                    Text("· Not available in calls")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .opacity(multiPressUsable ? 1 : 0.5)
    }

    // MARK: - Shared row parts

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
            case .defaultKey(let gesture): model.settings.setAction(combo, for: gesture)
            case .app(let bundleID, let gesture): model.settings.setAppAction(combo, bundleID: bundleID, gesture: gesture)
            }
        }
    }

    // MARK: - Per-app keys

    /// Per-app keys as a list with add (+) and remove (−) buttons below it.
    private var appRuleList: some View {
        VStack(spacing: 0) {
            if model.settings.appRules.isEmpty {
                Text("No apps added")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                ForEach(model.settings.appRules) { rule in
                    appRuleRows(rule)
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
                    if let selectedRule { expandedApps.remove(selectedRule) }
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

    /// An app row (single press) and, when expanded, its double and triple press rows.
    private func appRuleRows(_ rule: AppKeyRule) -> some View {
        let expanded = Binding(
            get: { expandedApps.contains(rule.bundleID) },
            set: { if $0 { expandedApps.insert(rule.bundleID) } else { expandedApps.remove(rule.bundleID) } }
        )
        return VStack(spacing: 0) {
            HStack {
                DisclosureChevron(isExpanded: expanded)
                Image(nsImage: AppCatalog.icon(forBundleID: rule.bundleID, size: 24))
                VStack(alignment: .leading) {
                    HStack(spacing: 6) {
                        Text(appName(for: rule.bundleID) ?? rule.bundleID)
                        if !expanded.wrappedValue, rule.hasMultiPressActions {
                            multiPressBadge(rule)
                        }
                    }
                    Text(rule.bundleID).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                appKeyControls(rule, gesture: .single)
            }
            if expanded.wrappedValue {
                ForEach([PressGesture.double, .triple], id: \.self) { gesture in
                    HStack {
                        multiPressLabel(gesture)
                        Spacer()
                        appKeyControls(rule, gesture: gesture)
                    }
                    .padding(.leading, DisclosureChevron.indent + 32)
                    .padding(.top, 6)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(selectedRule == rule.bundleID ? Color.accentColor.opacity(0.25) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { selectedRule = rule.bundleID }
    }

    /// The key, Record and Clear for one gesture of an app. Without a key, the app uses the default key for the gesture.
    private func appKeyControls(_ rule: AppKeyRule, gesture: PressGesture) -> some View {
        let fallback = KeyComboFormatter.displayString(model.settings.action(for: gesture))
        let target = RecordTarget.app(rule.bundleID, gesture)
        return HStack {
            keyLabel(for: target, combo: rule.action(for: gesture),
                     placeholder: String(localized: "Default (\(fallback))"))
                .opacity(gesture == .single || multiPressUsable ? 1 : 0.5)
            recorder(for: target)
            Button("Clear") { model.settings.setAppAction(nil, bundleID: rule.bundleID, gesture: gesture) }
                .disabled(rule.action(for: gesture) == nil)
        }
    }

    /// Shown on a collapsed app row when it has keys for double or triple presses.
    private func multiPressBadge(_ rule: AppKeyRule) -> some View {
        let count = [rule.doublePressAction, rule.triplePressAction].compactMap { $0 }.count
        return Text(verbatim: "+\(count)")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.secondary.opacity(0.2)))
            .help("Keys are also set for double or triple presses.")
    }

    private func appName(for bundleID: String) -> String? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map(AppCatalog.displayName(of:))
    }
}

/// The › / ⌄ button that shows or hides the double and triple press rows.
private struct DisclosureChevron: View {
    /// How far the child rows are indented: the chevron's width plus the row spacing.
    static let indent: CGFloat = 20

    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
        } label: {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .frame(width: 12, height: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(isExpanded ? "Hide double and triple presses" : "Show double and triple presses")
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

#Preview("Settings – double and triple presses off") {
    SettingsView(model: .preview(settings: { var s = Settings.previewSample; s.multiPressEnabled = false; return s }()),
                 openLog: {}, openPermissions: {}, openAbout: {})
        .frame(width: 600, height: 600)
}

#Preview("Settings – in a call") {
    SettingsView(model: .preview(inCall: true), openLog: {}, openPermissions: {}, openAbout: {})
        .frame(width: 600, height: 540)
}

#Preview("Settings – no per-app keys, error") {
    SettingsView(model: .preview(settings: Settings(), error: "Could not change the login item: example"),
                 openLog: {}, openPermissions: {}, openAbout: {})
        .frame(width: 600, height: 540)
}
#endif
