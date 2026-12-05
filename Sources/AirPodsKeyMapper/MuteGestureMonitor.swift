import AVFoundation
import CoreAudio

/// Receives AirPods presses during calls (input-mute gestures).
///
/// While another app is using the microphone (e.g. during a Google Meet call), an AirPods press is
/// treated as an input-mute toggle instead of play/pause, so it never reaches the Now Playing app.
/// This monitor checks every second whether another app is recording, and while it is:
/// - detects presses with `BluetoothMuteLogWatcher`;
/// - if microphone access is granted, opens microphone input (the audio is discarded) and registers
///   an input mute handler. On macOS 26 the handler is never called, but registering it while
///   recording suppresses the "AirPods can't control the microphone" notification.
@MainActor
final class MuteGestureMonitor {
    /// Called when a press should be converted to a key.
    var gestureHandler: (() -> Void)?
    /// Status messages for the log.
    var infoHandler: ((String) -> Void)?

    private(set) var isEnabled = false
    /// Whether another app is recording and presses are being watched.
    private(set) var isCapturing = false
    private var engine: AVAudioEngine?
    private let logWatcher = BluetoothMuteLogWatcher()
    private var logWatcherConfigured = false
    private var pollTask: Task<Void, Never>?

    static var micPermission: AVAudioApplication.recordPermission {
        AVAudioApplication.shared.recordPermission
    }

    /// Shows the permission prompt (only when undetermined). Calls `completion` on the main thread.
    static func requestMicPermission(completion: @escaping @MainActor @Sendable () -> Void = {}) {
        AVAudioApplication.requestRecordPermission { _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { completion() } }
        }
    }

    /// Starts or stops monitoring. Log watching and microphone input run only while another app is recording.
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            registerHandler()
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    self?.poll()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        } else {
            pollTask?.cancel()
            pollTask = nil
            stopCapture()
            logWatcher.stop()
            isCapturing = false
        }
    }

    /// Registered only to suppress the notification (presses are detected from the logs). Always reports the gesture as handled.
    private func registerHandler() {
        do {
            try Self.setAlwaysHandledMuteHandler()
        } catch {
            infoHandler?(String(localized: "Failed to register the input mute handler: \(error.localizedDescription)"))
        }
    }

    private func poll() {
        guard isEnabled else { return }
        let otherRecording = Self.otherProcessIsRecording()
        if otherRecording && !isCapturing {
            isCapturing = true
            startLogWatcher()
            startCapture()
            let watcher = logWatcher.isRunning ? String(localized: "running") : String(localized: "failed")
            let mic = engine != nil ? String(localized: "on") : String(localized: "off")
            infoHandler?(String(localized: "Another app is using the microphone. Started watching in-call presses (log watcher: \(watcher), microphone input: \(mic))."))
        } else if !otherRecording && isCapturing {
            stopCapture()
            logWatcher.stop()
            isCapturing = false
            infoHandler?(String(localized: "No other app is using the microphone. Stopped watching in-call presses."))
        }
    }

    private func startLogWatcher() {
        if !logWatcherConfigured {
            logWatcherConfigured = true
            logWatcher.outcomeHandler = { [weak self] outcome in
                switch outcome {
                case .handledByApp:
                    self?.infoHandler?(String(localized: "In-call press: the recording app (such as Zoom) toggled its own mute, so no key is sent."))
                case .rejected(let detail):
                    self?.infoHandler?(String(localized: "In-call press: the recording app does not support the mute gesture (\(detail)), so the key is sent."))
                case .noResult:
                    self?.infoHandler?(String(localized: "In-call press: no mute result was logged, so the key is sent."))
                }
                if outcome.sendsKey { self?.gestureHandler?() }
            }
            logWatcher.exitHandler = { [weak self] status in
                self?.infoHandler?(String(localized: "The log watcher exited (status \(String(status))). Reading the system log requires an admin user."))
            }
        }
        logWatcher.start()
    }

    // The callbacks below run on system threads, so they are created outside main-actor isolation.
    private nonisolated static func setAlwaysHandledMuteHandler() throws {
        try AVAudioApplication.shared.setInputMuteStateChangeHandler { _ in true }
    }

    private nonisolated static func installNoopTap(on input: AVAudioInputNode, format: AVAudioFormat) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { _, _ in }
    }

    /// Opens microphone input to suppress the notification (only with microphone access).
    private func startCapture() {
        guard Self.micPermission == .granted else { return }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { return }
        Self.installNoopTap(on: input, format: format)
        do {
            try engine.start()
            self.engine = engine
        } catch {
            input.removeTap(onBus: 0)
            infoHandler?(String(localized: "Could not open microphone input: \(error.localizedDescription)"))
        }
    }

    private func stopCapture() {
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
    }

    /// Whether any other process is running microphone input (CoreAudio process objects, macOS 14.2+).
    static func otherProcessIsRecording() -> Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return false }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return false }

        let myPID = getpid()
        for id in ids {
            var pid: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            var pidAddress = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyPID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectGetPropertyData(id, &pidAddress, 0, nil, &pidSize, &pid) == noErr, pid != myPID else {
                continue
            }
            var running: UInt32 = 0
            var runningSize = UInt32(MemoryLayout<UInt32>.size)
            var runningAddress = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningInput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectGetPropertyData(id, &runningAddress, 0, nil, &runningSize, &running) == noErr, running != 0 {
                return true
            }
        }
        return false
    }
}
