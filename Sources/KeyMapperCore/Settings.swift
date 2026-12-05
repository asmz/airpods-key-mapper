import Foundation

/// A key to send.
public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    /// Virtual key code (kVK_*).
    public var keyCode: UInt16
    /// CGEventFlags.rawValue (only Command / Shift / Option / Control are used).
    public var modifiers: UInt64
    /// Character captured when recording, for display. Special keys are named by KeyComboFormatter.
    public var label: String?

    public init(keyCode: UInt16, modifiers: UInt64 = 0, label: String? = nil) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    // Same bit values as CGEventFlags, defined here to avoid depending on CoreGraphics.
    public static let maskShift: UInt64 = 0x0002_0000
    public static let maskControl: UInt64 = 0x0004_0000
    public static let maskAlternate: UInt64 = 0x0008_0000
    public static let maskCommand: UInt64 = 0x0010_0000
    public static let modifierMask: UInt64 = maskShift | maskControl | maskAlternate | maskCommand

    public static let rightArrow = KeyCombo(keyCode: 0x7C)
}

/// A per-app key. While the app is frontmost, this key is sent instead of the default.
public struct AppKeyRule: Codable, Equatable, Sendable, Identifiable {
    public var bundleID: String
    /// nil means not set (the default key is used).
    public var action: KeyCombo?

    public var id: String { bundleID }

    public init(bundleID: String, action: KeyCombo? = nil) {
        self.bundleID = bundleID
        self.action = action
    }
}

public struct Settings: Codable, Equatable, Sendable {
    /// The key sent when AirPods are pressed (default). nil means nothing is sent.
    public var action: KeyCombo?
    public var feedbackSound: Bool
    /// Per-app keys, chosen by the frontmost app.
    public var appRules: [AppKeyRule]

    public init(action: KeyCombo? = .rightArrow, feedbackSound: Bool = false, appRules: [AppKeyRule] = []) {
        self.action = action
        self.feedbackSound = feedbackSound
        self.appRules = appRules
    }

    /// Returns the frontmost app's key if one is set, otherwise the default key.
    public func resolvedAction(frontmostBundleID: String?) -> KeyCombo? {
        if let front = frontmostBundleID, let ruled = appRule(for: front)?.action {
            return ruled
        }
        return action
    }

    public func appRule(for bundleID: String) -> AppKeyRule? {
        appRules.first(where: { $0.bundleID == bundleID })
    }

    /// Passing nil makes the app use the default key.
    public mutating func setAppAction(_ action: KeyCombo?, bundleID: String) {
        if let i = appRules.firstIndex(where: { $0.bundleID == bundleID }) {
            appRules[i].action = action
        } else {
            appRules.append(AppKeyRule(bundleID: bundleID, action: action))
        }
    }

    private enum CodingKeys: String, CodingKey { case action, feedbackSound, appRules }

    // Missing fields fall back to their defaults; unknown fields are ignored.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        action = c.contains(.action) ? try c.decodeIfPresent(KeyCombo.self, forKey: .action) : d.action
        feedbackSound = try c.decodeIfPresent(Bool.self, forKey: .feedbackSound) ?? d.feedbackSound
        appRules = try c.decodeIfPresent([AppKeyRule].self, forKey: .appRules) ?? d.appRules
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        // Encode nil ("send nothing") explicitly so it is not replaced by the default when loading.
        try c.encode(action, forKey: .action)
        try c.encode(feedbackSound, forKey: .feedbackSound)
        try c.encode(appRules, forKey: .appRules)
    }
}
