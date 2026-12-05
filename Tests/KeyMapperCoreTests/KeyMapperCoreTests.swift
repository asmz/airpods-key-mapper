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

    @Test func formatsCombo() {
        let c = KeyCombo(keyCode: 0x2E, modifiers: KeyCombo.maskCommand | KeyCombo.maskShift, label: "m")
        #expect(KeyComboFormatter.string(for: c) == "⇧⌘M")
        #expect(KeyComboFormatter.string(for: .rightArrow) == "→")
    }
}
