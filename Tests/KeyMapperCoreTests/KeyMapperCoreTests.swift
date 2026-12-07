import Testing
import Foundation
@testable import KeyMapperCore

@Suite struct MappingTests {
    let cmdD = KeyCombo(keyCode: 0x02, modifiers: KeyCombo.maskCommand, label: "d")
    let meet = "com.google.Chrome.app.kjgfgldnnfoeklkmfkjfagphfepbbdan"

    @Test func usesDefaultKey() {
        #expect(Settings().resolvedAction(frontmostBundleID: nil) == .rightArrow)
    }

    @Test func usesFrontmostAppRule() {
        var s = Settings()
        s.setAppAction(cmdD, bundleID: meet)
        #expect(s.resolvedAction(frontmostBundleID: meet) == cmdD)
        #expect(s.resolvedAction(frontmostBundleID: "com.tinyspeck.slackmacgap") == .rightArrow)
        // Unsetting falls back to the default.
        s.setAppAction(nil, bundleID: meet)
        #expect(s.resolvedAction(frontmostBundleID: meet) == .rightArrow)
    }

    @Test func eachGestureHasItsOwnKeys() {
        var s = Settings(doublePressAction: cmdD)
        s.setAppAction(.rightArrow, bundleID: meet, gesture: .triple)
        #expect(s.resolvedAction(frontmostBundleID: nil, gesture: .double) == cmdD)
        #expect(s.resolvedAction(frontmostBundleID: nil, gesture: .triple) == nil)
        // An app without a key for a gesture uses the default key for that gesture.
        #expect(s.resolvedAction(frontmostBundleID: meet, gesture: .double) == cmdD)
        #expect(s.resolvedAction(frontmostBundleID: meet, gesture: .triple) == .rightArrow)
        // Setting one gesture leaves the others unchanged.
        #expect(s.resolvedAction(frontmostBundleID: meet, gesture: .single) == .rightArrow)
        #expect(s.appRule(for: meet)?.action == nil)
        #expect(s.appRule(for: meet)?.hasMultiPressActions == true)
    }

    @Test func mapsRemoteCommandsToGestures() {
        #expect(PressGesture(remoteCommand: "togglePlayPause") == .single)
        #expect(PressGesture(remoteCommand: "play") == .single)
        #expect(PressGesture(remoteCommand: "pause") == .single)
        #expect(PressGesture(remoteCommand: "nextTrack") == .double)
        #expect(PressGesture(remoteCommand: "previousTrack") == .triple)
        #expect(PressGesture(remoteCommand: "skipForward") == nil)
        #expect(PressGesture.single.worksDuringCalls)
        #expect(!PressGesture.double.worksDuringCalls)
    }

    @Test func appRuleWorksEvenWhenDefaultIsNone() {
        var s = Settings(action: nil)
        s.setAppAction(cmdD, bundleID: meet)
        #expect(s.resolvedAction(frontmostBundleID: meet) == cmdD)
        #expect(s.resolvedAction(frontmostBundleID: nil) == nil)
    }
}

@Suite struct SettingsTests {
    @Test func decodesEmptyJSONWithDefaults() throws {
        let s = try JSONDecoder().decode(Settings.self, from: Data("{}".utf8))
        #expect(s == Settings())
    }

    @Test func ignoresUnknownFields() throws {
        let json = #"{"feedbackSound": true, "unknown": 1}"#
        let s = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        #expect(s.feedbackSound)
        #expect(s.action == .rightArrow)
    }

    @Test func roundTripsIncludingNoneAction() throws {
        var s = Settings(action: nil, feedbackSound: true)
        s.setAppAction(KeyCombo(keyCode: 0x02, modifiers: KeyCombo.maskCommand), bundleID: "com.google.Chrome")
        s.setAppAction(nil, bundleID: "com.example.unset")
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        #expect(decoded == s)
        #expect(decoded.action == nil)
    }

    @Test func decodesSettingsSavedBeforeMultiPress() throws {
        let json = #"{"action": {"keyCode": 2, "modifiers": 1048576}, "feedbackSound": false, "appRules": [{"bundleID": "com.google.Chrome", "action": null}]}"#
        let s = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        #expect(s.action == KeyCombo(keyCode: 2, modifiers: KeyCombo.maskCommand))
        #expect(s.doublePressAction == nil)
        #expect(s.triplePressAction == nil)
        #expect(s.appRules == [AppKeyRule(bundleID: "com.google.Chrome")])
    }

    @Test func roundTripsMultiPressKeys() throws {
        var s = Settings(doublePressAction: .rightArrow, triplePressAction: KeyCombo(keyCode: 0x7B))
        s.setAppAction(KeyCombo(keyCode: 0x02, modifiers: KeyCombo.maskCommand), bundleID: "com.google.Chrome", gesture: .double)
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        #expect(decoded == s)
    }

    @Test func formatsCombo() {
        let c = KeyCombo(keyCode: 0x2E, modifiers: KeyCombo.maskCommand | KeyCombo.maskShift, label: "m")
        #expect(KeyComboFormatter.string(for: c) == "⇧⌘M")
        #expect(KeyComboFormatter.string(for: .rightArrow) == "→")
    }
}
