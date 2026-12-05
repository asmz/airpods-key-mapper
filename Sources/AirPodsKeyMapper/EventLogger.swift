import Foundation
import Observation
import OSLog

/// A single log entry.
struct LogEntry: Identifiable, Sendable {
    enum Kind: String, Sendable {
        case remote = "Press", info = "Info"

        var label: String {
            switch self {
            case .remote: return String(localized: "Press")
            case .info: return String(localized: "Info")
            }
        }
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    var input = ""
    var result = ""
    var frontApp = ""
    var note = ""

    static let csvHeader = ["time", "kind", "input", "result", "frontmostApp", "note"]

    var timeString: String { Self.timeFormatter.string(from: date) }

    var csvFields: [String] { [timeString, kind.rawValue, input, result, frontApp, note] }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}

/// Event log. Writes to OSLog and keeps the latest 100 entries for the log window.
@MainActor
@Observable
final class EventLogger {
    static let maxEntries = 100
    static let subsystem = "beer.asmz.airpods-key-mapper"

    private(set) var entries: [LogEntry] = []

    @ObservationIgnored
    private let osLog = Logger(subsystem: EventLogger.subsystem, category: "events")

    func append(_ entry: LogEntry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.maxEntries { entries.removeLast(entries.count - Self.maxEntries) }
        let line = entry.csvFields.joined(separator: " | ")
        osLog.notice("\(line, privacy: .public)")
    }

    func info(_ message: String) {
        append(LogEntry(date: Date(), kind: .info, note: message))
    }

    func clear() { entries.removeAll() }

    /// CSV, oldest first.
    func csv() -> String {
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
