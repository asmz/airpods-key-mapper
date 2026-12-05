import Foundation
import KeyMapperCore
import os

/// Watches AirPods presses during calls via `log stream`.
///
/// While another app is recording, macOS treats an AirPods press as an input-mute gesture and
/// audioaccessoryd forwards it to the recording app. This succeeds for apps that adopt the
/// input-mute API (`AVAudioApplication`'s input mute handler), such as Zoom, but fails for
/// Chrome (Google Meet) and Electron apps, which play a reject chime ('inac' / 'what' errors).
///
/// Parsing the lines and matching presses with their outcome is done by `MuteLogLine` and
/// `InCallPressMatcher` in KeyMapperCore; this class runs `log stream` and the timeout timers.
/// Reading these logs requires the user to be in the admin group. See also: vinimlo/meetpods
@MainActor
final class BluetoothMuteLogWatcher {
    /// Called with the outcome of each in-call press.
    var outcomeHandler: ((InCallOutcome) -> Void)?
    /// Called when the `log` process exits (exit status).
    var exitHandler: ((Int32) -> Void)?

    private var process: Process?
    private var pipe: Pipe?
    private var matcher = InCallPressMatcher()

    var isRunning: Bool { process?.isRunning ?? false }

    func start() {
        guard !isRunning else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = [
            "stream", "--style", "ndjson", "--level", "default",
            "--predicate", MuteLogLine.predicate,
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let buffer = LineBuffer()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let lines = buffer.append(data).compactMap(MuteLogLine.parse)
            guard !lines.isEmpty else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    for line in lines { self?.handle(line) }
                }
            }
        }
        process.terminationHandler = { [weak self] p in
            let status = p.terminationStatus
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.handleExit(status) }
            }
        }
        do {
            try process.run()
            self.process = process
            self.pipe = pipe
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            exitHandler?(-1)
        }
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func handle(_ line: MuteLogLine) {
        emit(matcher.receive(line, at: Self.now))
        guard line == .press else { return }
        // Resolve the press if no outcome arrives in time. Expiry is decided by timestamps, so a late
        // timer (or one firing after stop()) never resolves a press early. The margin avoids waking too soon.
        let delay = matcher.timeout + 0.02
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self else { return }
            self.emit(self.matcher.expire(at: Self.now))
        }
    }

    private func emit(_ outcomes: [InCallOutcome]) {
        for outcome in outcomes { outcomeHandler?(outcome) }
    }

    func stop() {
        matcher.reset()
        pipe?.fileHandleForReading.readabilityHandler = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        pipe = nil
    }

    private func handleExit(_ status: Int32) {
        // Do not report an exit after stop() (process == nil).
        guard process != nil else { return }
        pipe?.fileHandleForReading.readabilityHandler = nil
        process = nil
        pipe = nil
        exitHandler?(status)
    }

    /// Reassembles lines that are split across read chunks.
    private final class LineBuffer: Sendable {
        private let lock = OSAllocatedUnfairLock(initialState: Data())

        func append(_ data: Data) -> [String] {
            lock.withLock { buffer in
                buffer.append(data)
                var lines: [String] = []
                while let newline = buffer.firstIndex(of: 0x0A) {
                    let line = buffer[buffer.startIndex..<newline]
                    lines.append(String(decoding: line, as: UTF8.self))
                    buffer.removeSubrange(buffer.startIndex...newline)
                }
                return lines
            }
        }
    }
}
