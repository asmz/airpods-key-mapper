import Foundation
import KeyMapperApp
import KeyMapperCore

struct TestError: LocalizedError {
    var errorDescription: String? { "test failure" }
}

@MainActor
final class FakeNowPlaying: NowPlayingService {
    var commandHandler: ((String) -> Void)?
    var isActive = false
    var keepsAudioActive = false
    var activateError: Error?
    var reacquireCount = 0
    var deactivateCount = 0

    func activate() throws {
        if let activateError { throw activateError }
        isActive = true
    }
    func reacquire() throws { reacquireCount += 1 }
    func deactivate() { deactivateCount += 1; isActive = false }

    /// Simulates a single AirPods press outside a call.
    func press() { commandHandler?("togglePlayPause") }
}

@MainActor
final class FakeInCallPresses: InCallPressService {
    var gestureHandler: (() -> Void)?
    var infoHandler: ((String) -> Void)?
    var isCapturing = false
    var enabled = false

    func setEnabled(_ enabled: Bool) { self.enabled = enabled }
}

@MainActor
final class FakePermissions: PermissionService {
    var accessibilityGranted = true
    var microphonePermission: MicrophonePermission = .undetermined
    var accessibilityRequests = 0
    var microphoneSettingsOpened = 0

    func requestAccessibility() { accessibilityRequests += 1 }
    func openAccessibilitySettings() {}
    func requestMicrophone(completion: @escaping @MainActor () -> Void) {
        microphonePermission = .granted
        completion()
    }
    func openMicrophoneSettings() { microphoneSettingsOpened += 1 }
}

@MainActor
final class FakeKeySender: KeySending {
    var sent: [KeyCombo] = []
    func send(_ combo: KeyCombo) { sent.append(combo) }
}

@MainActor
final class FakeSettingsStore: SettingsPersistence {
    var stored: Settings
    var saveCount = 0
    init(_ settings: Settings = Settings()) { stored = settings }
    func load() -> Settings { stored }
    func save(_ settings: Settings) { stored = settings; saveCount += 1 }
}

@MainActor
final class FakeLoginItem: LoginItemService {
    var isEnabled = false
    var error: Error?
    func setEnabled(_ enabled: Bool) throws {
        if let error { throw error }
        isEnabled = enabled
    }
}

@MainActor
final class FakeSystem: SystemContext {
    var frontmostBundleID: String?
    var uptime: TimeInterval = 100
    var soundsPlayed = 0
    func playFeedbackSound() { soundsPlayed += 1 }
}

/// An AppModel wired to fakes, with the fakes exposed for assertions.
@MainActor
struct Harness {
    let nowPlaying = FakeNowPlaying()
    let inCall = FakeInCallPresses()
    let permissions = FakePermissions()
    let keySender = FakeKeySender()
    let store: FakeSettingsStore
    let loginItem = FakeLoginItem()
    let system = FakeSystem()
    let model: AppModel

    init(settings: Settings = Settings()) {
        store = FakeSettingsStore(settings)
        model = AppModel(dependencies: AppDependencies(
            nowPlaying: nowPlaying, inCallPresses: inCall, permissions: permissions,
            keySender: keySender, settingsStore: store, loginItem: loginItem, system: system
        ))
    }
}
