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

/// How the AirPods were pressed.
public enum PressGesture: String, Codable, CaseIterable, Sendable {
    case single, double, triple

    /// The remote command that macOS sends to the Now Playing app for each gesture.
    public init?(remoteCommand: String) {
        switch remoteCommand {
        case "togglePlayPause", "play", "pause": self = .single
        case "nextTrack": self = .double
        case "previousTrack": self = .triple
        default: return nil
        }
    }

}

/// A per-app key. While the app is frontmost, these keys are sent instead of the default ones.
public struct AppKeyRule: Codable, Equatable, Sendable, Identifiable {
    public var bundleID: String
    /// Key for a single press. nil means not set (the default key is used).
    public var action: KeyCombo?
    /// Key for a double press. nil means not set (the default key is used).
    public var doublePressAction: KeyCombo?
    /// Key for a triple press. nil means not set (the default key is used).
    public var triplePressAction: KeyCombo?

    public var id: String { bundleID }

    public init(bundleID: String, action: KeyCombo? = nil,
                doublePressAction: KeyCombo? = nil, triplePressAction: KeyCombo? = nil) {
        self.bundleID = bundleID
        self.action = action
        self.doublePressAction = doublePressAction
        self.triplePressAction = triplePressAction
    }

    public func action(for gesture: PressGesture) -> KeyCombo? {
        switch gesture {
        case .single: return action
        case .double: return doublePressAction
        case .triple: return triplePressAction
        }
    }

    public mutating func setAction(_ combo: KeyCombo?, for gesture: PressGesture) {
        switch gesture {
        case .single: action = combo
        case .double: doublePressAction = combo
        case .triple: triplePressAction = combo
        }
    }

    /// Whether a key is set for a double or triple press.
    public var hasMultiPressActions: Bool { doublePressAction != nil || triplePressAction != nil }
}

public struct Settings: Codable, Equatable, Sendable {
    /// The default key for a single press. nil means nothing is sent.
    public var action: KeyCombo?
    /// The default key for a double press. nil means nothing is sent.
    public var doublePressAction: KeyCombo?
    /// The default key for a triple press. nil means nothing is sent.
    public var triplePressAction: KeyCombo?
    public var feedbackSound: Bool
    /// Whether double and triple presses are used. AirPods send them only while audio is streaming,
    /// so turning this on keeps a silent stream playing to the AirPods.
    public var multiPressEnabled: Bool
    /// Per-app keys, chosen by the frontmost app.
    public var appRules: [AppKeyRule]

    public init(action: KeyCombo? = .rightArrow, doublePressAction: KeyCombo? = nil, triplePressAction: KeyCombo? = nil,
                feedbackSound: Bool = false, multiPressEnabled: Bool = false, appRules: [AppKeyRule] = []) {
        self.action = action
        self.doublePressAction = doublePressAction
        self.triplePressAction = triplePressAction
        self.feedbackSound = feedbackSound
        self.multiPressEnabled = multiPressEnabled
        self.appRules = appRules
    }

    /// The default key for a gesture.
    public func action(for gesture: PressGesture) -> KeyCombo? {
        switch gesture {
        case .single: return action
        case .double: return doublePressAction
        case .triple: return triplePressAction
        }
    }

    public mutating func setAction(_ combo: KeyCombo?, for gesture: PressGesture) {
        switch gesture {
        case .single: action = combo
        case .double: doublePressAction = combo
        case .triple: triplePressAction = combo
        }
    }

    /// Returns the frontmost app's key for the gesture if one is set, otherwise the default key for the gesture.
    public func resolvedAction(frontmostBundleID: String?, gesture: PressGesture = .single) -> KeyCombo? {
        if let front = frontmostBundleID, let ruled = appRule(for: front)?.action(for: gesture) {
            return ruled
        }
        return action(for: gesture)
    }

    public func appRule(for bundleID: String) -> AppKeyRule? {
        appRules.first(where: { $0.bundleID == bundleID })
    }

    /// Passing nil makes the app use the default key for the gesture. Adds the app if it is not listed.
    public mutating func setAppAction(_ combo: KeyCombo?, bundleID: String, gesture: PressGesture = .single) {
        if let i = appRules.firstIndex(where: { $0.bundleID == bundleID }) {
            appRules[i].setAction(combo, for: gesture)
        } else {
            var rule = AppKeyRule(bundleID: bundleID)
            rule.setAction(combo, for: gesture)
            appRules.append(rule)
        }
    }

    private enum CodingKeys: String, CodingKey { case action, doublePressAction, triplePressAction, feedbackSound, multiPressEnabled, appRules }

    // Missing fields fall back to their defaults; unknown fields are ignored.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        action = c.contains(.action) ? try c.decodeIfPresent(KeyCombo.self, forKey: .action) : d.action
        doublePressAction = try c.decodeIfPresent(KeyCombo.self, forKey: .doublePressAction)
        triplePressAction = try c.decodeIfPresent(KeyCombo.self, forKey: .triplePressAction)
        feedbackSound = try c.decodeIfPresent(Bool.self, forKey: .feedbackSound) ?? d.feedbackSound
        multiPressEnabled = try c.decodeIfPresent(Bool.self, forKey: .multiPressEnabled) ?? d.multiPressEnabled
        appRules = try c.decodeIfPresent([AppKeyRule].self, forKey: .appRules) ?? d.appRules
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        // Encode nil ("send nothing") explicitly so it is not replaced by the default when loading.
        try c.encode(action, forKey: .action)
        try c.encodeIfPresent(doublePressAction, forKey: .doublePressAction)
        try c.encodeIfPresent(triplePressAction, forKey: .triplePressAction)
        try c.encode(feedbackSound, forKey: .feedbackSound)
        try c.encode(multiPressEnabled, forKey: .multiPressEnabled)
        try c.encode(appRules, forKey: .appRules)
    }
}
