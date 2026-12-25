import Foundation
import Testing
@testable import CraCore

/// Chromium's own dialogs in the space's colour, by Chromium's own preference (Elena, 25 Dec 2026).
struct ChromiumThemeTests {
    @Test func aColourIsAnOpaqueSignedNumber() throws {
        let prefs = try #require(ChromiumTheme.preferences(accent: "#6B5BD6"))
        #expect(prefs.map(\.pref) == ["browser.theme.color_variant2", "browser.theme.user_color2"])
        #expect(prefs.map(\.json) == ["1", "-9741354"])
        #expect(ChromiumTheme.preferences(accent: "#FFFFFF")?.last?.json == "-1")
    }

    /// 0 is Chromium's "no colour": black must not be it.
    @Test func blackIsAColourToo() {
        #expect(ChromiumTheme.preferences(accent: "#000000")?.last?.json == "-16777216")
        #expect(ChromiumTheme.preferences(accent: "blue") == nil)
    }

    @Test func aProfileTakesTheSpaceInItsWindow() {
        let work = UUID()
        let profile = { (space: String) in space.hasPrefix("work") ? work : nil }
        let spaces = ChromiumTheme.spaces(shown: ["home 2"], all: ["home 1", "home 2", "work 1", "work 2"], profile: profile)
        #expect(spaces == [nil: "home 2", work: "work 1"])
    }
}
