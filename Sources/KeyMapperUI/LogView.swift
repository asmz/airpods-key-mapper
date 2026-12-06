import AppKit
import KeyMapperApp
import SwiftUI

/// Log window: shows the latest 100 entries and copies them as CSV.
struct LogView: View {
    let logger: EventLogger

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Latest \(String(logger.entries.count)) entries (newest first)")
                Spacer()
                Button("Copy as CSV") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(logger.csv(), forType: .string)
                }
                Button("Clear") { logger.clear() }
            }
            .padding(8)

            Table(logger.entries) {
                TableColumn("Time") { (e: LogEntry) in Text(e.timeString).monospacedDigit() }.width(90)
                TableColumn("Type") { (e: LogEntry) in Text(e.kind.label) }.width(40)
                TableColumn("Input") { (e: LogEntry) in Text(e.input) }.width(min: 140, ideal: 240)
                TableColumn("Result") { (e: LogEntry) in Text(e.result) }.width(min: 120, ideal: 200)
                TableColumn("Frontmost App") { (e: LogEntry) in Text(e.frontApp) }.width(min: 100, ideal: 180)
                TableColumn("Note") { (e: LogEntry) in Text(e.note) }.width(min: 100, ideal: 260)
            }
            .font(.system(.body, design: .monospaced))
        }
        .frame(minWidth: 760, minHeight: 360)
    }
}

#if DEBUG
#Preview("Log") {
    LogView(logger: AppModel.previewWithLog().logger)
}
#endif
