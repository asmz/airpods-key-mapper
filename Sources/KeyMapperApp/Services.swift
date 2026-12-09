import Foundation
import KeyMapperCore

// The macOS-facing parts the app needs. KeyMapperSystem provides the real implementations;
// tests and SwiftUI previews pass stand-ins.

/// Receives AirPods presses as play/pause commands by being the Now Playing app.
@MainActor
public protocol NowPlayingService: AnyObject {
    /// Called for a play/pause command (a single AirPods press), with the command name.
    var commandHandler: ((String) -> Void)? { get set }
    /// Status messages for the log.
    var infoHandler: ((String) -> Void)? { get set }
    var isActive: Bool { get }
    /// Whether to keep streaming silence to the AirPods, which they need to send double and triple presses.
    var keepsAudioActive: Bool { get set }
    func activate() throws
    /// Takes Now Playing back after another player has taken it.
    func reacquire() throws
    func deactivate()
}

/// Receives AirPods presses during calls, when they arrive as input-mute gestures instead of play/pause.
@MainActor
public protocol InCallPressService: AnyObject {
    /// Called when an in-call press should be converted to a key.
    var gestureHandler: (() -> Void)? { get set }
    /// Status messages for the log.
    var infoHandler: ((String) -> Void)? { get set }
    /// Whether another app is recording and presses are being watched.
    var isCapturing: Bool { get }
    func setEnabled(_ enabled: Bool)
}

public enum MicrophonePermission: Sendable {
    case undetermined, denied, granted
}

/// Accessibility (required to send keys) and microphone (optional) permissions.
@MainActor
public protocol PermissionService: AnyObject {
    var accessibilityGranted: Bool { get }
    /// Shows the system prompt (only when undetermined).
    func requestAccessibility()
    func openAccessibilitySettings()
    var microphonePermission: MicrophonePermission { get }
    /// Shows the system prompt (only when undetermined) and calls `completion` on the main actor.
    func requestMicrophone(completion: @escaping @MainActor () -> Void)
    func openMicrophoneSettings()
}

@MainActor
public protocol KeySending: AnyObject {
    func send(_ combo: KeyCombo)
}

@MainActor
public protocol SettingsPersistence: AnyObject {
    func load() -> Settings
    func save(_ settings: Settings)
}

@MainActor
public protocol LoginItemService: AnyObject {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool) throws
}

/// Facts about the running system that a press depends on.
@MainActor
public protocol SystemContext: AnyObject {
    var frontmostBundleID: String? { get }
    /// A monotonic timestamp in seconds.
    var uptime: TimeInterval { get }
}

/// Everything AppModel talks to outside the process.
@MainActor
public struct AppDependencies {
    public var nowPlaying: any NowPlayingService
    public var inCallPresses: any InCallPressService
    public var permissions: any PermissionService
    public var keySender: any KeySending
    public var settingsStore: any SettingsPersistence
    public var loginItem: any LoginItemService
    public var system: any SystemContext

    public init(
        nowPlaying: any NowPlayingService,
        inCallPresses: any InCallPressService,
        permissions: any PermissionService,
        keySender: any KeySending,
        settingsStore: any SettingsPersistence,
        loginItem: any LoginItemService,
        system: any SystemContext
    ) {
        self.nowPlaying = nowPlaying
        self.inCallPresses = inCallPresses
        self.permissions = permissions
        self.keySender = keySender
        self.settingsStore = settingsStore
        self.loginItem = loginItem
        self.system = system
    }
}
