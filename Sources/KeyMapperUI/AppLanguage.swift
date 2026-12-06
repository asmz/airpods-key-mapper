import AppKit

/// The app's display language, stored as the per-app `AppleLanguages` preference
/// (the same setting as System Settings → General → Language & Region → Applications).
/// macOS reads it at launch, so a change takes effect after the app restarts.
public enum AppLanguage: String, CaseIterable, Identifiable {
    case automatic
    case english = "en"
    case japanese = "ja"

    public var id: String { rawValue }

    private static let key = "AppleLanguages"

    /// The localization the UI is shown in for this run. Captured at launch by `captureDisplayedLocalization()`.
    @MainActor private(set) static var displayedLocalization = "en"

    @MainActor public static func captureDisplayedLocalization() {
        displayedLocalization = Bundle.main.preferredLocalizations.first ?? "en"
    }

    /// Whether choosing `language` changes the UI language, which requires a restart.
    @MainActor static func needsRestart(for language: AppLanguage) -> Bool {
        language.resolvedLocalization != displayedLocalization
    }

    /// The localization this choice resolves to. Automatic follows the system language list.
    private var resolvedLocalization: String {
        if self != .automatic { return rawValue }
        let system = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[Self.key] as? [String]
        return Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: system).first ?? "en"
    }

    static var current: AppLanguage {
        let domain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
        guard let first = (domain?[key] as? [String])?.first else { return .automatic }
        return first.hasPrefix("ja") ? .japanese : first.hasPrefix("en") ? .english : .automatic
    }

    static func set(_ language: AppLanguage) {
        if language == .automatic {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set([language.rawValue], forKey: key)
        }
    }

    /// Starts a new instance after this one quits.
    @MainActor
    static func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 0.5; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? process.run()
        NSApp.terminate(nil)
    }
}
