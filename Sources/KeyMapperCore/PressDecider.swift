import Foundation

/// What to do with an AirPods press.
public enum PressDecision: Equatable, Sendable {
    /// A second press arrived too soon after the previous one (e.g. play followed by togglePlayPause).
    case ignoredDuplicate
    /// No key is assigned for the gesture, for the frontmost app or as the default.
    case nothingAssigned
    case send(KeyCombo)
}

/// Decides whether a press sends a key, and which one.
public struct PressDecider: Sendable {
    /// Presses closer together than this are treated as one.
    public var dedupeInterval: TimeInterval
    private var lastPress: TimeInterval?

    public init(dedupeInterval: TimeInterval = 0.3) {
        self.dedupeInterval = dedupeInterval
    }

    /// - Parameter time: a monotonic timestamp in seconds (e.g. system uptime).
    public mutating func decide(at time: TimeInterval, gesture: PressGesture = .single,
                                frontmostBundleID: String?, settings: Settings) -> PressDecision {
        if let last = lastPress, time - last < dedupeInterval {
            return .ignoredDuplicate
        }
        lastPress = time
        guard let combo = settings.resolvedAction(frontmostBundleID: frontmostBundleID, gesture: gesture) else {
            return .nothingAssigned
        }
        return .send(combo)
    }
}
