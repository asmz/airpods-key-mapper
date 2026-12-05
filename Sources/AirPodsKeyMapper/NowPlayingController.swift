import AVFoundation
import KeyMapperCore
import MediaPlayer

/// Receives AirPods button presses through MediaRemote.
///
/// AirPods presses do not go through NX_SYSDEFINED events (CGEventTap). MediaRemote delivers them
/// directly to the Now Playing app, and launches Music.app if there is none. This app therefore
/// becomes the Now Playing app and receives the remote commands.
/// Becoming Now Playing requires starting audio output, so the controller plays silence for
/// 0.5 seconds and then keeps Now Playing in the paused state.
@MainActor
final class NowPlayingController {
    /// Called for a play/pause remote command (a single AirPods press), with the command name.
    var commandHandler: ((String) -> Void)?

    private(set) var isActive = false
    private var engine: AVAudioEngine?
    private var pauseTask: Task<Void, Never>?
    private var targets: [(MPRemoteCommand, Any)] = []

    /// Becomes Now Playing: plays brief silence, publishes Now Playing info and registers commands. Switches to paused after 0.5 seconds.
    func activate() throws {
        if isActive { return }
        try startSilence()
        registerCommands()
        setNowPlayingInfo(playing: true)
        isActive = true
        pauseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.enterPaused()
        }
    }

    private func enterPaused() {
        guard isActive else { return }
        engine?.stop()
        engine = nil
        setNowPlayingInfo(playing: false)
    }

    private func setNowPlayingInfo(playing: Bool) {
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: "AirPods Key Mapper",
            MPMediaItemPropertyArtist: String(localized: "Converting AirPods presses to keys"),
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: 0.0,
            MPNowPlayingInfoPropertyIsLiveStream: true,
        ]
        center.playbackState = playing ? .playing : .paused
    }

    /// Gives up Now Playing so that other players receive the controls again.
    func deactivate() {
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
    func reacquire() throws {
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
        ]
        for (command, name) in entries {
            command.isEnabled = true
            let token = command.addTarget { [weak self] _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.commandHandler?(name) }
                }
                return .success
            }
            targets.append((command, token))
        }
        // Only single presses (play/pause) are handled.
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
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
