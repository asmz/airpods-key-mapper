import AppKit
import AVFoundation
import CoreAudio
import KeyMapperApp
import KeyMapperCore
import MediaPlayer

/// Receives AirPods button presses through MediaRemote.
///
/// AirPods presses do not go through NX_SYSDEFINED events (CGEventTap). MediaRemote delivers them
/// directly to the Now Playing app, and launches Music.app if there is none. This app therefore
/// becomes the Now Playing app and receives the remote commands.
/// Becoming Now Playing requires starting audio output, so the controller plays silence for
/// 0.5 seconds and keeps reporting "playing" afterwards.
///
/// AirPods send a double or triple press as next or previous track only while audio is streaming
/// to them; otherwise every press arrives as play. With `keepsAudioActive`, the controller keeps
/// streaming silence while the default output is a Bluetooth device and the display is on.
///
/// The Now Playing app also receives commands from other sources: the media keys and Control Center
/// (sent by rcd), and macOS itself, which sends pause when an AirPod is taken out of an ear and play
/// when it is put back. Only commands sent by bluetoothd (AirPods presses) are converted.
@MainActor
public final class NowPlayingController: NowPlayingService {
    public var commandHandler: ((String) -> Void)?
    public var infoHandler: ((String) -> Void)?

    public private(set) var isActive = false
    public var keepsAudioActive = false {
        didSet { if keepsAudioActive != oldValue { updateSilence() } }
    }

    private var engine: AVAudioEngine?
    /// True during the brief silence that `activate()` plays to become Now Playing.
    private var activating = false
    private var pauseTask: Task<Void, Never>?
    private var targets: [(MPRemoteCommand, Any)] = []
    private var screensAsleep = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var outputListener: AudioObjectPropertyListenerBlock?

    public init() {}

    /// Becomes Now Playing: plays brief silence, publishes Now Playing info and registers commands.
    public func activate() throws {
        if isActive { return }
        try startSilence()
        registerCommands()
        publishPlayingInfo()
        startObserving()
        isActive = true
        activating = true
        pauseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            self.activating = false
            self.updateSilence()
        }
    }

    /// Starts or stops the silent stream to match `keepsAudioActive`, the output device and the display.
    private func updateSilence() {
        guard isActive, !activating else { return }
        let wanted = keepsAudioActive && !screensAsleep && Self.defaultOutputIsBluetooth()
        if wanted, engine == nil {
            try? startSilence()
        } else if !wanted, engine != nil {
            stopSilence()
        }
    }

    /// Publishes Now Playing info in the "playing" state.
    private func publishPlayingInfo() {
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: "AirPods Key Mapper",
            MPMediaItemPropertyArtist: String(localized: "Converting AirPods presses to keys"),
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: 0.0,
            MPNowPlayingInfoPropertyIsLiveStream: true,
        ]
        center.playbackState = .playing
    }

    /// Gives up Now Playing so that other players receive the controls again.
    public func deactivate() {
        guard isActive else { return }
        pauseTask?.cancel()
        pauseTask = nil
        activating = false
        stopObserving()
        unregisterCommands()
        let center = MPNowPlayingInfoCenter.default()
        center.playbackState = .stopped
        center.nowPlayingInfo = nil
        stopSilence()
        isActive = false
    }

    /// Takes Now Playing back after another app has taken it.
    public func reacquire() throws {
        deactivate()
        try activate()
    }

    // MARK: - Silence

    private func startSilence() throws {
        let engine = AVAudioEngine()
        let format = engine.outputNode.inputFormat(forBus: 0)
        let source = Self.makeSilenceSource()
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
        self.engine = engine
    }

    private func stopSilence() {
        engine?.stop()
        engine = nil
    }

    /// The render block runs on the audio thread, so it must not inherit main-actor isolation.
    private nonisolated static func makeSilenceSource() -> AVAudioSourceNode {
        AVAudioSourceNode { _, _, _, audioBufferList -> OSStatus in
            for buffer in UnsafeMutableAudioBufferListPointer(audioBufferList) {
                if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
            }
            return noErr
        }
    }

    // MARK: - Display and output device

    private func startObserving() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        func observe(_ center: NotificationCenter, _ name: Notification.Name, asleep: Bool) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setScreensAsleep(asleep) }
            }
            observers.append((center, token))
        }
        observe(workspace, NSWorkspace.screensDidSleepNotification, asleep: true)
        observe(workspace, NSWorkspace.screensDidWakeNotification, asleep: false)
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification, asleep: true)
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification, asleep: false)
        observe(distributed, Notification.Name("com.apple.screenIsLocked"), asleep: true)
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked"), asleep: false)

        // The engine stops when its device's format changes (for example when a call starts).
        let token = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil,
                                                           queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.outputDeviceChanged() }
        }
        observers.append((NotificationCenter.default, token))

        // A new output device needs a new engine, so the stream is restarted on every change.
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.outputDeviceChanged() }
        }
        var address = Self.defaultOutputAddress
        if AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener) == noErr {
            outputListener = listener
        }
    }

    private func stopObserving() {
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        if let outputListener {
            var address = Self.defaultOutputAddress
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, outputListener)
        }
        outputListener = nil
    }

    private func setScreensAsleep(_ asleep: Bool) {
        screensAsleep = asleep
        updateSilence()
    }

    private func outputDeviceChanged() {
        guard !activating else { return }
        stopSilence()
        updateSilence()
    }

    private static var defaultOutputAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    /// Whether the default output device is a Bluetooth device (such as AirPods).
    static func defaultOutputIsBluetooth() -> Bool {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = defaultOutputAddress
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else {
            return false
        }
        var transport: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyTransportType
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &transport) == noErr else { return false }
        return transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
    }

    // MARK: - Remote commands

    private func registerCommands() {
        let center = MPRemoteCommandCenter.shared()
        let entries: [(MPRemoteCommand, String)] = [
            (center.togglePlayPauseCommand, "togglePlayPause"),
            (center.playCommand, "play"),
            (center.pauseCommand, "pause"),
            // AirPods send a double press as next track and a triple press as previous track.
            (center.nextTrackCommand, "nextTrack"),
            (center.previousTrackCommand, "previousTrack"),
        ]
        for (command, name) in entries {
            command.isEnabled = true
            let token = command.addTarget { [weak self] event in
                let source = Self.source(of: event)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        switch source {
                        case .airPods:
                            // Report "playing" again, in case another app changed the Now Playing state.
                            if self.isActive { self.publishPlayingInfo() }
                            self.commandHandler?(name)
                        case .macOS:
                            self.infoHandler?(String(localized: "Ignored “\(name)” sent by macOS itself (for example when an AirPod is taken out of an ear)."))
                        case .other(let sender):
                            self.infoHandler?(String(localized: "Ignored “\(name)” sent by \(sender), not by the AirPods (for example a media key or Control Center)."))
                        }
                    }
                }
                return .success
            }
            targets.append((command, token))
        }
        center.changePlaybackPositionCommand.isEnabled = false
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
    }

    /// Where a command came from, read from its options. The options are not public API, so if they
    /// cannot be read, the command is treated as an AirPods press.
    private nonisolated static func source(of event: MPRemoteCommandEvent) -> RemoteCommandSource {
        guard event.responds(to: NSSelectorFromString("mediaRemoteOptions")),
              let options = event.value(forKey: "mediaRemoteOptions") as? NSDictionary else { return .airPods }
        return RemoteCommandSource(senderID: options["kMRMediaRemoteOptionSenderID"].map { String(describing: $0) })
    }

    private func unregisterCommands() {
        for (command, token) in targets {
            command.removeTarget(token)
            command.isEnabled = false
        }
        targets.removeAll()
    }
}
