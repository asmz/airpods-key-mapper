import Foundation
import Observation
import OSLog

/// A single log entry.
public struct LogEntry: Identifiable, Sendable {
    public enum Kind: String, Sendable {
        case remote = "Press", info = "Info"

        public var label: String {
            switch self {
            case .remote: return String(localized: "Press")
            case .info: return String(localized: "Info")
            }
        }
    }

    public let id = UUID()
    public let date: Date
    public let kind: Kind
    public var input = ""
    public var result = ""
    public var frontApp = ""
    public var note = ""

    public init(date: Date, kind: Kind, input: String = "", result: String = "", frontApp: String = "", note: String = "") {
        self.date = date
        self.kind = kind
        self.input = input
        self.result = result
        self.frontApp = frontApp
        self.note = note
    }

    public static let csvHeader = ["time", "kind", "input", "result", "frontmostApp", "note"]

    public var timeString: String { Self.timeFormatter.string(from: date) }

    public var csvFields: [String] { [timeString, kind.rawValue, input, result, frontApp, note] }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}

/// Event log. Writes to OSLog and keeps the latest 100 entries for the log window.
@MainActor
@Observable
public final class EventLogger {
    public static let maxEntries = 100
    public static let subsystem = "beer.asmz.airpods-key-mapper"

    public private(set) var entries: [LogEntry] = []

    public init() {}

    @ObservationIgnored
    private let osLog = Logger(subsystem: EventLogger.subsystem, category: "events")

    public func append(_ entry: LogEntry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.maxEntries { entries.removeLast(entries.count - Self.maxEntries) }
        let line = entry.csvFields.joined(separator: " | ")
        osLog.notice("\(line, privacy: .public)")
    }

    public func info(_ message: String) {
        append(LogEntry(date: Date(), kind: .info, note: message))
    }

    public func clear() { entries.removeAll() }

    /// CSV, oldest first.
    public func csv() -> String {
        func escape(_ s: String) -> String {
            s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" })
                ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        var lines = [LogEntry.csvHeader.joined(separator: ",")]
        for e in entries.reversed() {
            lines.append(e.csvFields.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }
}
