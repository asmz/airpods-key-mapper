import AppKit
import KeyMapperCore
import Observation
import ServiceManagement

enum AppStatus {
    case active, permissionMissing

    var label: String {
        switch self {
        case .active: return String(localized: "Running")
        case .permissionMissing: return String(localized: "Permission required")
        }
    }

    /// Menu bar icon.
    var icon: NSImage {
        switch self {
        case .active:
            return MenuBarIcon.image
        case .permissionMissing:
            return NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: label) ?? MenuBarIcon.image
        }
    }
}

/// App state, and the wiring from receiving a press to choosing and sending a key.
@MainActor
@Observable
final class AppModel {
    var settings: Settings {
        didSet {
            if settings != oldValue { SettingsStore.save(settings) }
        }
    }

    private(set) var postGranted = false
    /// Microphone access (optional; only used to suppress the in-call notification).
    private(set) var micGranted = false
    private(set) var launchAtLogin = false
    /// Whether this app has registered as the Now Playing app to receive AirPods commands.
    /// Another player can still take over later; macOS does not report that.
    private(set) var nowPlayingActive = false
    /// Whether in-call presses are being watched (another app is recording).
    private(set) var muteGestureCapturing = false
    var lastError: String?

    let logger = EventLogger()

    @ObservationIgnored private let nowPlaying = NowPlayingController()
    @ObservationIgnored private let muteMonitor = MuteGestureMonitor()
    @ObservationIgnored private var pressDecider = PressDecider()
    @ObservationIgnored private var healthCheckTask: Task<Void, Never>?
    @ObservationIgnored private var started = false

    init() {
        settings = SettingsStore.load()
    }

    var status: AppStatus {
        if !postGranted { return .permissionMissing }
        return .active
    }

    // MARK: - Startup

    func start() {
        guard !started else { return }
        started = true

        nowPlaying.commandHandler = { [unowned self] name in self.handlePress(name: name) }
        muteMonitor.gestureHandler = { [unowned self] in
            self.handlePress(name: "muteGesture (in call)")
        }
        muteMonitor.infoHandler = { [unowned self] message in
            self.logger.info(message)
            self.muteGestureCapturing = self.muteMonitor.isCapturing
        }

        refreshPermissions()
        // Prompts on first launch (no prompt if already decided).
        if !postGranted { PermissionManager.requestAccessibility() }
        // Microphone access is optional, so it is not requested at launch (users can grant it from the Permissions window).

        refreshLaunchAtLogin()
        acquireNowPlaying()
        // In-call presses (`log stream` runs only while another app is recording).
        muteMonitor.setEnabled(true)

        // Reflect permission changes.
        healthCheckTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                self?.refreshPermissions()
            }
        }
    }

    func refreshPermissions() {
        let old = postGranted
        postGranted = PermissionManager.accessibilityGranted
        micGranted = MuteGestureMonitor.micPermission == .granted
        if started, old != postGranted {
            logger.info(postGranted ? String(localized: "Accessibility access was granted.") : String(localized: "Accessibility access was revoked."))
        }
    }

    /// Requests microphone access from the Permissions window. Opens System Settings if access was already denied.
    func requestMicPermission() {
        if MuteGestureMonitor.micPermission == .undetermined {
            MuteGestureMonitor.requestMicPermission { [weak self] in self?.refreshPermissions() }
        } else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
        }
    }

    // MARK: - Now Playing (receiving AirPods commands)

    /// Registers as the Now Playing app at launch.
    private func acquireNowPlaying() {
        do {
            try nowPlaying.activate()
            logger.info(String(localized: "Started accepting AirPods presses."))
        } catch {
            lastError = String(localized: "Could not start accepting AirPods presses: \(error.localizedDescription)")
            logger.info(lastError ?? "")
        }
        nowPlayingActive = nowPlaying.isActive
    }

    /// Takes Now Playing back after another player has taken it (from the menu).
    func reacquireNowPlaying() {
        guard nowPlaying.isActive else { acquireNowPlaying(); return }
        do {
            try nowPlaying.reacquire()
            lastError = nil
            logger.info(String(localized: "Took back AirPods control."))
        } catch {
            lastError = String(localized: "Could not start accepting AirPods presses: \(error.localizedDescription)")
        }
        nowPlayingActive = nowPlaying.isActive
    }

    /// Handles an AirPods press (a play/pause remote command or an in-call mute gesture).
    private func handlePress(name: String) {
        let now = ProcessInfo.processInfo.systemUptime
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        var entry = LogEntry(date: Date(), kind: .remote, input: name, frontApp: front ?? "")
        defer { logger.append(entry) }

        switch pressDecider.decide(at: now, frontmostBundleID: front, settings: settings) {
        case .ignoredDuplicate:
            entry.result = String(localized: "Ignored (duplicate)")
        case .nothingAssigned:
            entry.result = String(localized: "Nothing sent (no key assigned)")
        case .send(let combo):
            entry.result = String(localized: "Sent \(KeyComboFormatter.string(for: combo))")
            KeySender.send(combo)
            if settings.feedbackSound { NSSound(named: "Tink")?.play() }
        }
    }

    /// Stops the `log stream` process and microphone input on quit.
    func shutdown() {
        muteMonitor.setEnabled(false)
        nowPlaying.deactivate()
    }

    // MARK: - Launch at login

    func refreshLaunchAtLogin() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            lastError = String(localized: "Could not change the login item: \(error.localizedDescription)")
        }
        refreshLaunchAtLogin()
    }
}
