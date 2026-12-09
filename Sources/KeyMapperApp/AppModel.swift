import Foundation
import KeyMapperCore
import Observation

public enum AppStatus: Sendable {
    case active, permissionMissing

    public var label: String {
        switch self {
        case .active: return String(localized: "Running")
        case .permissionMissing: return String(localized: "Permission required")
        }
    }
}

/// App state, and the wiring from receiving a press to choosing and sending a key.
@MainActor
@Observable
public final class AppModel {
    public var settings: Settings {
        didSet {
            if settings != oldValue { dependencies.settingsStore.save(settings) }
            dependencies.nowPlaying.keepsAudioActive = settings.multiPressEnabled
        }
    }

    public private(set) var postGranted = false
    /// Microphone access (optional; only used to suppress the in-call notification).
    public private(set) var micGranted = false
    public private(set) var launchAtLogin = false
    /// Whether this app has registered as the Now Playing app to receive AirPods commands.
    /// Another player can still take over later; macOS does not report that.
    public private(set) var nowPlayingActive = false
    /// Whether in-call presses are being watched (another app is recording).
    /// While this is true, double and triple presses do not reach this app.
    public private(set) var muteGestureCapturing = false
    public var lastError: String?

    public let logger = EventLogger()

    @ObservationIgnored private let dependencies: AppDependencies
    @ObservationIgnored private var pressDecider = PressDecider()
    @ObservationIgnored private var healthCheckTask: Task<Void, Never>?
    @ObservationIgnored private var started = false

    public init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        settings = dependencies.settingsStore.load()
        refreshPermissions()
        refreshLaunchAtLogin()
    }

    public var status: AppStatus {
        postGranted ? .active : .permissionMissing
    }

    // MARK: - Startup

    public func start() {
        guard !started else { return }
        started = true

        dependencies.nowPlaying.commandHandler = { [unowned self] name in
            guard var gesture = PressGesture(remoteCommand: name) else { return }
            // With double and triple presses off, they still arrive while other audio is streaming
            // to the AirPods (such as a notification sound). Treat every press as a single press then.
            if !self.settings.multiPressEnabled { gesture = .single }
            self.handlePress(name: name, gesture: gesture)
        }
        dependencies.nowPlaying.infoHandler = { [unowned self] message in
            self.logger.info(message)
        }
        dependencies.inCallPresses.gestureHandler = { [unowned self] in
            self.handlePress(name: "muteGesture (in call)", gesture: .single)
        }
        dependencies.inCallPresses.infoHandler = { [unowned self] message in
            self.logger.info(message)
            self.muteGestureCapturing = self.dependencies.inCallPresses.isCapturing
        }

        refreshPermissions()
        // Prompts on first launch (no prompt if already decided).
        if !postGranted { dependencies.permissions.requestAccessibility() }
        // Microphone access is optional, so it is not requested at launch (users can grant it from the Permissions window).

        refreshLaunchAtLogin()
        dependencies.nowPlaying.keepsAudioActive = settings.multiPressEnabled
        acquireNowPlaying()
        // In-call presses (`log stream` runs only while another app is recording).
        dependencies.inCallPresses.setEnabled(true)

        // Reflect permission changes.
        healthCheckTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                self?.refreshPermissions()
            }
        }
    }

    /// Stops the `log stream` process and microphone input on quit.
    public func shutdown() {
        healthCheckTask?.cancel()
        dependencies.inCallPresses.setEnabled(false)
        dependencies.nowPlaying.deactivate()
    }

    // MARK: - Permissions

    public func refreshPermissions() {
        let old = postGranted
        postGranted = dependencies.permissions.accessibilityGranted
        micGranted = dependencies.permissions.microphonePermission == .granted
        if started, old != postGranted {
            logger.info(postGranted ? String(localized: "Accessibility access was granted.") : String(localized: "Accessibility access was revoked."))
        }
    }

    public func requestAccessibility() {
        dependencies.permissions.requestAccessibility()
    }

    public func openAccessibilitySettings() {
        dependencies.permissions.openAccessibilitySettings()
    }

    /// Requests microphone access from the Permissions window. Opens System Settings if access was already denied.
    public func requestMicPermission() {
        if dependencies.permissions.microphonePermission == .undetermined {
            dependencies.permissions.requestMicrophone { [weak self] in self?.refreshPermissions() }
        } else {
            dependencies.permissions.openMicrophoneSettings()
        }
    }

    // MARK: - Now Playing (receiving AirPods commands)

    /// Registers as the Now Playing app at launch.
    private func acquireNowPlaying() {
        do {
            try dependencies.nowPlaying.activate()
            logger.info(String(localized: "Started accepting AirPods presses."))
        } catch {
            lastError = String(localized: "Could not start accepting AirPods presses: \(error.localizedDescription)")
            logger.info(lastError ?? "")
        }
        nowPlayingActive = dependencies.nowPlaying.isActive
    }

    /// Takes Now Playing back after another player has taken it (from the menu).
    public func reacquireNowPlaying() {
        guard dependencies.nowPlaying.isActive else { acquireNowPlaying(); return }
        do {
            try dependencies.nowPlaying.reacquire()
            lastError = nil
            logger.info(String(localized: "Took back AirPods control."))
        } catch {
            lastError = String(localized: "Could not start accepting AirPods presses: \(error.localizedDescription)")
        }
        nowPlayingActive = dependencies.nowPlaying.isActive
    }

    // MARK: - Presses

    /// Handles an AirPods press (a remote command or an in-call mute gesture).
    private func handlePress(name: String, gesture: PressGesture) {
        let front = dependencies.system.frontmostBundleID
        var entry = LogEntry(date: Date(), kind: .remote, input: "\(gesture.label) (\(name))", frontApp: front ?? "")
        defer { logger.append(entry) }

        switch pressDecider.decide(at: dependencies.system.uptime, gesture: gesture,
                                   frontmostBundleID: front, settings: settings) {
        case .ignoredDuplicate:
            entry.result = String(localized: "Ignored (duplicate)")
        case .nothingAssigned:
            entry.result = String(localized: "Nothing sent (no key assigned)")
        case .send(let combo):
            entry.result = String(localized: "Sent \(KeyComboFormatter.string(for: combo))")
            dependencies.keySender.send(combo)
        }
    }

    // MARK: - Launch at login

    public func refreshLaunchAtLogin() {
        launchAtLogin = dependencies.loginItem.isEnabled
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try dependencies.loginItem.setEnabled(enabled)
        } catch {
            lastError = String(localized: "Could not change the login item: \(error.localizedDescription)")
        }
        refreshLaunchAtLogin()
    }
}
