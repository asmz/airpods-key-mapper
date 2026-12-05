import Foundation

/// A system log line about an in-call AirPods press.
///
/// While another app is recording, macOS treats an AirPods press as an input-mute gesture.
/// bluetoothd logs the press, and audioaccessoryd logs whether forwarding it to the recording app succeeded.
public enum MuteLogLine: Equatable, Sendable {
    /// bluetoothd received the press ("Received Software Mute").
    case press
    /// The recording app toggled its own mute ("toggleInputMute returned with error: NULL").
    case handled
    /// The recording app does not support the gesture (error detail, e.g. "Code=1768841571").
    case rejected(String)

    public static let pressMarker = "Received Software Mute"
    public static let resultMarker = "toggleInputMute returned with error:"
    static let successMarker = "toggleInputMute returned with error: NULL"

    /// The `log stream` predicate that selects the lines this parser understands.
    public static let predicate =
        "(process == \"bluetoothd\" AND eventMessage CONTAINS \"\(pressMarker)\")"
        + " OR (process == \"audioaccessoryd\" AND eventMessage CONTAINS \"\(resultMarker)\")"

    /// Classifies one line of `log stream --style ndjson` output. Returns nil for headers and unrelated lines.
    public static func parse(_ raw: String) -> MuteLogLine? {
        guard raw.hasPrefix("{") else { return nil }
        if raw.contains(pressMarker) { return .press }
        guard raw.contains(resultMarker) else { return nil }
        if raw.contains(successMarker) { return .handled }
        // e.g. Error Domain=NSOSStatusErrorDomain Code=1768841571 "(null)"
        let detail = raw.range(of: "Code=").map { r in
            String(raw[r.upperBound...].prefix { $0.isNumber || $0 == "-" })
        } ?? ""
        return .rejected(detail.isEmpty ? "unknown error" : "Code=\(detail)")
    }
}

/// The outcome of an in-call press.
public enum InCallOutcome: Equatable, Sendable {
    /// The recording app toggled its own mute; no key should be sent.
    case handledByApp
    /// The recording app does not support the gesture; send the key.
    case rejected(String)
    /// No outcome was logged in time; send the key anyway.
    case noResult

    public var sendsKey: Bool { self != .handledByApp }
}

/// Matches in-call presses with their outcome lines.
///
/// Each press waits up to `timeout` for an outcome. Outcomes are matched to the oldest waiting press.
/// A press with no outcome in time resolves as `.noResult`, so presses keep working even if
/// the log wording changes.
public struct InCallPressMatcher: Sendable {
    public var timeout: TimeInterval
    /// Timestamps of presses waiting for an outcome, oldest first.
    private var pending: [TimeInterval] = []

    public init(timeout: TimeInterval = 0.3) {
        self.timeout = timeout
    }

    public var hasPendingPresses: Bool { !pending.isEmpty }

    /// Feeds a log line received at `time` and returns the presses it resolves.
    /// Presses that timed out before `time` are resolved first.
    public mutating func receive(_ line: MuteLogLine, at time: TimeInterval) -> [InCallOutcome] {
        var outcomes = expire(at: time)
        switch line {
        case .press:
            pending.append(time)
        case .handled:
            if !pending.isEmpty { pending.removeFirst(); outcomes.append(.handledByApp) }
        case .rejected(let detail):
            if !pending.isEmpty { pending.removeFirst(); outcomes.append(.rejected(detail)) }
        }
        return outcomes
    }

    /// Resolves presses that have waited `timeout` or longer as `.noResult`.
    public mutating func expire(at time: TimeInterval) -> [InCallOutcome] {
        let expired = pending.prefix { time - $0 >= timeout }.count
        pending.removeFirst(expired)
        return Array(repeating: .noResult, count: expired)
    }

    /// Drops all waiting presses (when watching stops).
    public mutating func reset() {
        pending.removeAll()
    }
}
