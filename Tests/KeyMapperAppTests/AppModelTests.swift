import Testing
import KeyMapperApp
import KeyMapperCore

@MainActor
@Suite struct PressFlowTests {
    let cmdD = KeyCombo(keyCode: 0x02, modifiers: KeyCombo.maskCommand, label: "d")
    let meet = "com.google.Chrome.app.kjgfgldnnfoeklkmfkjfagphfepbbdan"

    @Test func pressSendsDefaultKeyAndLogsIt() {
        let h = Harness()
        h.model.start()
        h.nowPlaying.press()
        #expect(h.keySender.sent == [.rightArrow])
        let entry = h.model.logger.entries.first
        #expect(entry?.kind == .remote)
        #expect(entry?.input == "Single press (togglePlayPause)")
        #expect(entry?.result == "Sent →")
    }

    @Test func pressUsesFrontmostAppKey() {
        var settings = Settings()
        settings.setAppAction(cmdD, bundleID: meet)
        let h = Harness(settings: settings)
        h.system.frontmostBundleID = meet
        h.model.start()
        h.nowPlaying.press()
        #expect(h.keySender.sent == [cmdD])
        #expect(h.model.logger.entries.first?.frontApp == meet)
    }

    @Test func secondPressWithinDedupeIntervalIsIgnored() {
        let h = Harness()
        h.model.start()
        h.nowPlaying.press()
        h.system.uptime += 0.1
        h.nowPlaying.press()
        h.system.uptime += 0.5
        h.nowPlaying.press()
        #expect(h.keySender.sent.count == 2)
        #expect(h.model.logger.entries[1].result == "Ignored (duplicate)")
    }

    @Test func inCallGestureSendsKey() {
        let h = Harness()
        h.model.start()
        h.inCall.gestureHandler?()
        #expect(h.keySender.sent == [.rightArrow])
        #expect(h.model.logger.entries.first?.input == "Single press (muteGesture (in call))")
    }

    @Test func doubleAndTriplePressesUseTheirOwnKeys() {
        var settings = Settings(doublePressAction: cmdD, multiPressEnabled: true)
        settings.setAppAction(.rightArrow, bundleID: meet, gesture: .triple)
        let h = Harness(settings: settings)
        h.system.frontmostBundleID = meet
        h.model.start()
        h.nowPlaying.commandHandler?("nextTrack")
        h.system.uptime += 0.5
        h.nowPlaying.commandHandler?("previousTrack")
        #expect(h.keySender.sent == [cmdD, .rightArrow])
        let presses = h.model.logger.entries.filter { $0.kind == .remote }
        #expect(presses.map(\.input) == ["Triple press (previousTrack)", "Double press (nextTrack)"])
    }

    @Test func multiPressOffTreatsEveryPressAsSingle() {
        let h = Harness(settings: Settings(doublePressAction: cmdD))
        h.model.start()
        h.nowPlaying.commandHandler?("nextTrack")
        #expect(h.keySender.sent == [.rightArrow])
        let presses = h.model.logger.entries.filter { $0.kind == .remote }
        #expect(presses.map(\.input) == ["Single press (nextTrack)"])
    }

    @Test func unassignedDoublePressSendsNothing() {
        let h = Harness(settings: Settings(multiPressEnabled: true))
        h.model.start()
        h.nowPlaying.commandHandler?("nextTrack")
        #expect(h.keySender.sent.isEmpty)
        #expect(h.model.logger.entries.first?.result == "Nothing sent (no key assigned)")
    }

    @Test func unknownRemoteCommandIsIgnored() {
        let h = Harness()
        h.model.start()
        h.nowPlaying.commandHandler?("skipForward")
        #expect(h.keySender.sent.isEmpty)
        #expect(!h.model.logger.entries.contains { $0.kind == .remote })
    }

    @Test func nothingIsSentWithoutAKey() {
        let h = Harness(settings: Settings(action: nil))
        h.model.start()
        h.nowPlaying.press()
        #expect(h.keySender.sent.isEmpty)
        #expect(h.model.logger.entries.first?.result == "Nothing sent (no key assigned)")
    }

    @Test func soundPlaysOnlyWhenEnabled() {
        let h = Harness()
        h.model.start()
        h.nowPlaying.press()
        #expect(h.system.soundsPlayed == 0)
        h.model.settings.feedbackSound = true
        h.system.uptime += 1
        h.nowPlaying.press()
        #expect(h.system.soundsPlayed == 1)
    }
}

@MainActor
@Suite struct LifecycleTests {
    @Test func startAcquiresNowPlayingAndWatchesCalls() {
        let h = Harness()
        h.model.start()
        #expect(h.model.nowPlayingActive)
        #expect(h.inCall.enabled)
        #expect(h.model.lastError == nil)
    }

    @Test func nowPlayingFailureIsReported() {
        let h = Harness()
        h.nowPlaying.activateError = TestError()
        h.model.start()
        #expect(!h.model.nowPlayingActive)
        #expect(h.model.lastError == "Could not start accepting AirPods presses: test failure")
    }

    @Test func reacquireTakesNowPlayingBack() {
        let h = Harness()
        h.model.start()
        h.model.reacquireNowPlaying()
        #expect(h.nowPlaying.reacquireCount == 1)
        #expect(h.model.logger.entries.first?.note == "Took back AirPods control.")
    }

    @Test func inCallStatusMessagesAreLoggedAndReflected() {
        let h = Harness()
        h.model.start()
        h.inCall.isCapturing = true
        h.inCall.infoHandler?("watching")
        #expect(h.model.muteGestureCapturing)
        #expect(h.model.logger.entries.first?.note == "watching")
    }

    @Test func shutdownStopsServices() {
        let h = Harness()
        h.model.start()
        h.model.shutdown()
        #expect(!h.inCall.enabled)
        #expect(h.nowPlaying.deactivateCount == 1)
    }
}

@MainActor
@Suite struct PermissionAndSettingsTests {
    @Test func missingAccessibilityIsRequestedAtLaunch() {
        let h = Harness()
        h.permissions.accessibilityGranted = false
        h.model.start()
        #expect(h.model.status == .permissionMissing)
        #expect(h.permissions.accessibilityRequests == 1)
    }

    @Test func grantedAccessibilityIsNotRequested() {
        let h = Harness()
        h.model.start()
        #expect(h.model.status == .active)
        #expect(h.permissions.accessibilityRequests == 0)
    }

    @Test func undeterminedMicrophoneIsRequested() {
        let h = Harness()
        h.model.requestMicPermission()
        #expect(h.model.micGranted)
        #expect(h.permissions.microphoneSettingsOpened == 0)
    }

    @Test func deniedMicrophoneOpensSettings() {
        let h = Harness()
        h.permissions.microphonePermission = .denied
        h.model.requestMicPermission()
        #expect(!h.model.micGranted)
        #expect(h.permissions.microphoneSettingsOpened == 1)
    }

    @Test func settingsAreLoadedAndSavedOnChange() {
        let h = Harness(settings: Settings(action: nil, feedbackSound: true))
        #expect(h.model.settings.action == nil)
        #expect(h.model.settings.feedbackSound)
        h.model.settings.feedbackSound = false
        #expect(h.store.saveCount == 1)
        #expect(h.store.stored.feedbackSound == false)
        // Assigning an equal value does not save again.
        h.model.settings.feedbackSound = false
        #expect(h.store.saveCount == 1)
    }

    @Test func multiPressSettingKeepsAudioActive() {
        let h = Harness(settings: Settings(multiPressEnabled: true))
        h.model.start()
        #expect(h.nowPlaying.keepsAudioActive)
        h.model.settings.multiPressEnabled = false
        #expect(!h.nowPlaying.keepsAudioActive)
    }

    @Test func launchAtLoginChanges() {
        let h = Harness()
        h.model.setLaunchAtLogin(true)
        #expect(h.model.launchAtLogin)
        #expect(h.model.lastError == nil)
    }

    @Test func launchAtLoginFailureIsReported() {
        let h = Harness()
        h.loginItem.error = TestError()
        h.model.setLaunchAtLogin(true)
        #expect(!h.model.launchAtLogin)
        #expect(h.model.lastError == "Could not change the login item: test failure")
    }
}
