import Testing
@testable import KeyMapperCore

@Suite struct PressDeciderTests {
    let cmdD = KeyCombo(keyCode: 0x02, modifiers: KeyCombo.maskCommand, label: "d")
    let meet = "com.google.Chrome.app.kjgfgldnnfoeklkmfkjfagphfepbbdan"

    @Test func sendsDefaultKey() {
        var d = PressDecider()
        #expect(d.decide(at: 10, frontmostBundleID: nil, settings: Settings()) == .send(.rightArrow))
    }

    @Test func ignoresPressesWithinDedupeInterval() {
        var d = PressDecider()
        let s = Settings()
        #expect(d.decide(at: 10.0, frontmostBundleID: nil, settings: s) == .send(.rightArrow))
        #expect(d.decide(at: 10.2, frontmostBundleID: nil, settings: s) == .ignoredDuplicate)
        // A press 0.3 s or more after the last accepted press is sent again.
        #expect(d.decide(at: 10.3, frontmostBundleID: nil, settings: s) == .send(.rightArrow))
    }

    @Test func ignoredPressDoesNotExtendTheInterval() {
        var d = PressDecider()
        let s = Settings()
        _ = d.decide(at: 10.0, frontmostBundleID: nil, settings: s)
        #expect(d.decide(at: 10.25, frontmostBundleID: nil, settings: s) == .ignoredDuplicate)
        #expect(d.decide(at: 10.35, frontmostBundleID: nil, settings: s) == .send(.rightArrow))
    }

    @Test func usesFrontmostAppKey() {
        var d = PressDecider()
        var s = Settings()
        s.setAppAction(cmdD, bundleID: meet)
        #expect(d.decide(at: 10, frontmostBundleID: meet, settings: s) == .send(cmdD))
    }

    @Test func usesTheKeyForTheGesture() {
        var d = PressDecider()
        let s = Settings(doublePressAction: cmdD)
        #expect(d.decide(at: 10, gesture: .double, frontmostBundleID: nil, settings: s) == .send(cmdD))
        #expect(d.decide(at: 11, gesture: .triple, frontmostBundleID: nil, settings: s) == .nothingAssigned)
    }

    @Test func reportsNothingAssigned() {
        var d = PressDecider()
        #expect(d.decide(at: 10, frontmostBundleID: nil, settings: Settings(action: nil)) == .nothingAssigned)
    }
}

/// Lines in the shape `log stream --style ndjson` prints, with message text taken from real logs.
enum SampleLines {
    static let press = #"{"eventMessage":"Received Software Mute (control cmd 0x27)","processImagePath":"\/usr\/sbin\/bluetoothd","messageType":"Default"}"#
    static let handled = #"{"eventMessage":"toggleInputMute returned with error: NULL","processImagePath":"\/usr\/libexec\/audioaccessoryd","messageType":"Default"}"#
    static let inactive = #"{"eventMessage":"toggleInputMute returned with error: Error Domain=NSOSStatusErrorDomain Code=1768841571 \"(null)\"","processImagePath":"\/usr\/libexec\/audioaccessoryd","messageType":"Default"}"#
    static let what = #"{"eventMessage":"toggleInputMute returned with error: Error Domain=NSOSStatusErrorDomain Code=2003329396 \"(null)\"","processImagePath":"\/usr\/libexec\/audioaccessoryd","messageType":"Default"}"#
    static let header = "Filtering the log data using \"process == \\\"bluetoothd\\\"\""
}

@Suite struct MuteLogLineTests {
    @Test func parsesPress() {
        #expect(MuteLogLine.parse(SampleLines.press) == .press)
    }

    @Test func parsesHandledByApp() {
        #expect(MuteLogLine.parse(SampleLines.handled) == .handled)
    }

    @Test func parsesRejectionWithErrorCode() {
        #expect(MuteLogLine.parse(SampleLines.inactive) == .rejected("Code=1768841571"))
        #expect(MuteLogLine.parse(SampleLines.what) == .rejected("Code=2003329396"))
    }

    @Test func rejectionWithoutCodeIsStillARejection() {
        let line = #"{"eventMessage":"toggleInputMute returned with error: something else"}"#
        #expect(MuteLogLine.parse(line) == .rejected("unknown error"))
    }

    @Test func ignoresHeadersAndUnrelatedLines() {
        #expect(MuteLogLine.parse(SampleLines.header) == nil)
        #expect(MuteLogLine.parse("") == nil)
        #expect(MuteLogLine.parse(#"{"eventMessage":"unrelated message"}"#) == nil)
    }

    @Test func predicateSelectsBothMessages() {
        #expect(MuteLogLine.predicate.contains("Received Software Mute"))
        #expect(MuteLogLine.predicate.contains("toggleInputMute returned with error:"))
    }
}

@Suite struct InCallPressMatcherTests {
    @Test func outcomeResolvesThePress() {
        var m = InCallPressMatcher()
        #expect(m.receive(.press, at: 10.0) == [])
        #expect(m.receive(.handled, at: 10.1) == [.handledByApp])
        #expect(!m.hasPendingPresses)
    }

    @Test func rejectionResolvesThePress() {
        var m = InCallPressMatcher()
        _ = m.receive(.press, at: 10.0)
        #expect(m.receive(.rejected("Code=1768841571"), at: 10.1) == [.rejected("Code=1768841571")])
    }

    @Test func pressWithoutOutcomeExpiresAfterTimeout() {
        var m = InCallPressMatcher()
        _ = m.receive(.press, at: 10.0)
        #expect(m.expire(at: 10.29) == [])
        #expect(m.expire(at: 10.3) == [.noResult])
        #expect(!m.hasPendingPresses)
    }

    @Test func lateOutcomeIsIgnoredAfterExpiry() {
        var m = InCallPressMatcher()
        _ = m.receive(.press, at: 10.0)
        // The timer has not fired yet, but the outcome arrives after the timeout:
        // the press resolves as no result, and the outcome has no press left to match.
        #expect(m.receive(.handled, at: 10.5) == [.noResult])
    }

    @Test func outcomeWithoutPressIsIgnored() {
        var m = InCallPressMatcher()
        #expect(m.receive(.handled, at: 10.0) == [])
        #expect(m.receive(.rejected("Code=1"), at: 10.0) == [])
    }

    @Test func outcomesMatchPressesInOrder() {
        var m = InCallPressMatcher()
        _ = m.receive(.press, at: 10.0)
        _ = m.receive(.press, at: 10.1)
        #expect(m.receive(.rejected("Code=1"), at: 10.15) == [.rejected("Code=1")])
        #expect(m.receive(.handled, at: 10.2) == [.handledByApp])
    }

    @Test func resetDropsWaitingPresses() {
        var m = InCallPressMatcher()
        _ = m.receive(.press, at: 10.0)
        m.reset()
        #expect(m.expire(at: 11.0) == [])
    }

    @Test func onlyHandledByAppSkipsTheKey() {
        #expect(!InCallOutcome.handledByApp.sendsKey)
        #expect(InCallOutcome.rejected("Code=1").sendsKey)
        #expect(InCallOutcome.noResult.sendsKey)
    }
}

@Suite struct RemoteCommandSourceTests {
    @Test func bluetoothdIsAnAirPodsPress() {
        let id = "SenderDevice = <Mac>, SenderBundleIdentifier = <com.apple.bluetoothd>, SenderPID = <417>"
        #expect(RemoteCommandSource(senderID: id) == .airPods)
    }

    @Test func otherProcessesAreNotPresses() {
        let id = "SenderDevice = <Mac>, SenderBundleIdentifier = <com.apple.rcd>, SenderPID = <47089>"
        #expect(RemoteCommandSource(senderID: id) == .other("com.apple.rcd"))
    }

    @Test func missingSenderIDIsMacOSItself() {
        #expect(RemoteCommandSource(senderID: nil) == .macOS)
    }

    @Test func unrecognizedSenderIDIsTreatedAsAPress() {
        #expect(RemoteCommandSource(senderID: "something else") == .airPods)
    }
}
