import AppKit
import KeyMapperApp
import ServiceManagement

/// Launch at login, registered for the app bundle itself.
@MainActor
public final class MainAppLoginItem: LoginItemService {
    public init() {}

    public var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    public func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

@MainActor
public final class LiveSystemContext: SystemContext {
    public init() {}

    public var frontmostBundleID: String? { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    public var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    public func playFeedbackSound() { NSSound(named: "Tink")?.play() }
}

extension AppDependencies {
    /// The real macOS implementations.
    public static func live() -> AppDependencies {
        AppDependencies(
            nowPlaying: NowPlayingController(),
            inCallPresses: MuteGestureMonitor(),
            permissions: SystemPermissions(),
            keySender: KeySender(),
            settingsStore: UserDefaultsSettingsStore(),
            loginItem: MainAppLoginItem(),
            system: LiveSystemContext()
        )
    }
}
