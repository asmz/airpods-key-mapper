#if DEBUG
import Foundation
import KeyMapperApp
import KeyMapperCore

// Stand-in services so SwiftUI previews can show AppModel states without touching macOS.

@MainActor
private final class PreviewNowPlaying: NowPlayingService {
    var commandHandler: ((String) -> Void)?
    var infoHandler: ((String) -> Void)?
    var isActive = true
    var keepsAudioActive = false
    func activate() throws {}
    func reacquire() throws {}
    func deactivate() {}
}

@MainActor
private final class PreviewInCallPresses: InCallPressService {
    var gestureHandler: (() -> Void)?
    var infoHandler: ((String) -> Void)?
    var isCapturing = false
    func setEnabled(_ enabled: Bool) {}
}

@MainActor
private final class PreviewPermissions: PermissionService {
    var accessibilityGranted: Bool
    var microphonePermission: MicrophonePermission
    init(accessibility: Bool, microphone: Bool) {
        accessibilityGranted = accessibility
        microphonePermission = microphone ? .granted : .undetermined
    }
    func requestAccessibility() {}
    func openAccessibilitySettings() {}
    func requestMicrophone(completion: @escaping @MainActor () -> Void) {}
    func openMicrophoneSettings() {}
}

@MainActor
private final class PreviewKeySender: KeySending {
    func send(_ combo: KeyCombo) {}
}

@MainActor
private final class PreviewSettingsStore: SettingsPersistence {
    let settings: Settings
    init(_ settings: Settings) { self.settings = settings }
    func load() -> Settings { settings }
    func save(_ settings: Settings) {}
}

@MainActor
private final class PreviewLoginItem: LoginItemService {
    var isEnabled = false
    func setEnabled(_ enabled: Bool) throws { isEnabled = enabled }
}

@MainActor
private final class PreviewSystem: SystemContext {
    var frontmostBundleID: String? { nil }
    var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

extension AppModel {
    /// A started AppModel for previews.
    /// - Parameter inCall: whether another app is recording, so in-call presses are being watched.
    static func preview(
        settings: Settings = .previewSample,
        accessibility: Bool = true,
        microphone: Bool = false,
        inCall: Bool = false,
        error: String? = nil
    ) -> AppModel {
        let inCallPresses = PreviewInCallPresses()
        let model = AppModel(dependencies: AppDependencies(
            nowPlaying: PreviewNowPlaying(),
            inCallPresses: inCallPresses,
            permissions: PreviewPermissions(accessibility: accessibility, microphone: microphone),
            keySender: PreviewKeySender(),
            settingsStore: PreviewSettingsStore(settings),
            loginItem: PreviewLoginItem(),
            system: PreviewSystem()
        ))
        model.start()
        if inCall {
            inCallPresses.isCapturing = true
            inCallPresses.infoHandler?("Another app is using the microphone.")
        }
        model.lastError = error
        return model
    }

    /// A model whose log already has a few entries.
    static func previewWithLog() -> AppModel {
        let model = preview()
        model.logger.info("Started accepting AirPods presses.")
        model.logger.append(LogEntry(date: Date(), kind: .remote, input: "togglePlayPause", result: "Sent ⌥⇧⌘M", frontApp: "com.apple.Safari"))
        model.logger.append(LogEntry(date: Date(), kind: .remote, input: "muteGesture (in call)", result: "Sent ⌘D",
                                     frontApp: "com.google.Chrome.app.kjgfgldnnfoeklkmfkjfagphfepbbdan"))
        return model
    }
}

extension Settings {
    /// Default keys with double and triple presses on, plus two apps, one of which also has a key for a triple press.
    static var previewSample: Settings {
        var settings = Settings(action: KeyCombo(keyCode: 0x2E, modifiers: KeyCombo.maskCommand | KeyCombo.maskShift | KeyCombo.maskAlternate, label: "m"),
                                doublePressAction: KeyCombo(keyCode: 0x31, label: " "),
                                multiPressEnabled: true)
        settings.setAppAction(KeyCombo(keyCode: 0x02, modifiers: KeyCombo.maskCommand, label: "d"),
                              bundleID: "com.apple.Safari")
        settings.setAppAction(KeyCombo(keyCode: 0x0E, modifiers: KeyCombo.maskCommand | KeyCombo.maskShift, label: "e"),
                              bundleID: "com.apple.Safari", gesture: .triple)
        settings.setAppAction(KeyCombo(keyCode: 0x7B), bundleID: "com.apple.Notes")
        return settings
    }
}
#endif
