import CraCore
import Foundation
import Testing

/// "Leave Favorites out of ⌘1 to ⌘9" (Arc's "Include Favorites in Ordering", 2022). What the numbers open is
/// Tests/StoreTests.swift's (numbersWithoutFavorites).
struct NumbersSkipFavoritesTests {
    /// Off as Arc starts, kept, merged from another Mac, reported like every switch, and found by Settings search.
    @Test func offByDefaultAndSaved() throws {
        #expect(!AppSettings().numbersSkipFavorites)
        #expect(!(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).numbersSkipFavorites))
        var on = AppSettings()
        on.numbersSkipFavorites = true
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(on)).numbersSkipFavorites)
        #expect(SettingsMerge.merge(base: AppSettings(), local: AppSettings(), remote: on).numbersSkipFavorites)
        #expect(UsageStats.reportedSettings.contains("numbersSkipFavorites"))
        #expect(SettingsIndex.entries.contains { $0.title == "Leave Favorites out of ⌘1 to ⌘9" && $0.page == .behavior })
    }
}
