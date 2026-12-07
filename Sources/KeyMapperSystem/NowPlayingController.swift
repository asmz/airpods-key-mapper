import AVFoundation
import KeyMapperApp
import MediaPlayer

/// Receives AirPods button presses through MediaRemote.
///
/// AirPods presses do not go through NX_SYSDEFINED events (CGEventTap). MediaRemote delivers them
/// directly to the Now Playing app, and launches Music.app if there is none. This app therefore
/// becomes the Now Playing app and receives the remote commands.
/// Becoming Now Playing requires starting audio output, so the controller plays silence for
/// 0.5 seconds. After that no audio is output, but Now Playing keeps reporting "playing":
/// while macOS reports "paused", AirPods send every press as play, so double and triple presses
/// (next and previous track) only arrive while it reports "playing".
@MainActor
public final class NowPlayingController: NowPlayingService {
    public var commandHandler: ((String) -> Void)?

    public private(set) var isActive = false
    private var engine: AVAudioEngine?
    private var pauseTask: Task<Void, Never>?
    private var targets: [(MPRemoteCommand, Any)] = []

    public init() {}

    /// Becomes Now Playing: plays brief silence, publishes Now Playing info and registers commands.
    /// Stops the silence after 0.5 seconds and keeps reporting "playing".
    public func activate() throws {
        if isActive { return }
        try startSilence()
        registerCommands()
        publishPlayingInfo()
        isActive = true
        pauseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.stopSilence()
        }
    }

    /// Stops the audio output. Now Playing stays in the "playing" state.
    private func stopSilence() {
        guard isActive else { return }
        engine?.stop()
        engine = nil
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
        unregisterCommands()
        let center = MPNowPlayingInfoCenter.default()
        center.playbackState = .stopped
        center.nowPlayingInfo = nil
        engine?.stop()
        engine = nil
        isActive = false
    }

    /// Takes Now Playing back after another app has taken it.
    public func reacquire() throws {
        deactivate()
        try activate()
    }

    private func startSilence() throws {
        let engine = AVAudioEngine()
        let format = engine.outputNode.inputFormat(forBus: 0)
        let source = Self.makeSilenceSource()
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
        self.engine = engine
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
            let token = command.addTarget { [weak self] _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        // Report "playing" again. Right after the audio route changes, AirPods can
                        // treat the state as paused and send the next press as play.
                        if self.isActive { self.publishPlayingInfo() }
                        self.commandHandler?(name)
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

    private func unregisterCommands() {
        for (command, token) in targets {
            command.removeTarget(token)
            command.isEnabled = false
        }
        targets.removeAll()
    }
}
