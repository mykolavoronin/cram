import CraCore
import Foundation
import Testing

/// What Spotlight finds of Cra's tabs and spaces.
struct SpotlightEntryTests {
    private let id = UUID()

    @Test func aTabIsFoundByItsTitleWithItsSiteAndSpace() throws {
        let entry = try #require(SpotlightEntry.tab(id, title: "Flights to Oslo", address: "https://www.example.org/f?q=1", space: "Travel"))
        #expect(entry.title == "Flights to Oslo")
        #expect(entry.detail == "example.org · Travel")
        #expect(entry.url?.absoluteString == "https://www.example.org/f?q=1")
        #expect(SpotlightEntry.tab(id, title: "", address: "https://example.org/", space: " ")?.detail == "example.org")
    }

    @Test func pagesOnlyCraOpensAreLeftOut() {
        for address in ["", "chrome://settings", "cra://newtab", "data:text/html,hi", "file:///Users/x/a.html"] {
            #expect(SpotlightEntry.tab(id, title: "Page", address: address, space: "Home") == nil, "\(address)")
        }
        #expect(SpotlightEntry.space(id, title: "  ") == nil, "a space with no name has nothing to find")
        #expect(SpotlightEntry.space(id, title: "Work")?.url == nil)
    }

    @Test func aPickedEntryLeadsBackToItsTabOrSpace() {
        for target in [SpotlightEntry.Target.tab(id), .space(id)] {
            #expect(SpotlightEntry.Target(identifier: target.identifier) == target)
        }
        for text in ["", "tab", "tab.", "tab.nope", "folder." + id.uuidString, id.uuidString] {
            #expect(SpotlightEntry.Target(identifier: text) == nil, "\(text)")
        }
    }

    @Test func aFavoriteTwoSpacesShareIsListedOnce() {
        let a = SpotlightEntry.tab(id, title: "Mail", address: "https://mail.example/", space: "Home")!
        let b = SpotlightEntry.tab(id, title: "Mail", address: "https://mail.example/", space: "Work")!
        #expect(SpotlightEntry.unique([a, b]) == [a])
    }

    @Test func onlyWhatChangedIsWrittenAgain() {
        let other = UUID(), new = UUID()
        let kept = SpotlightEntry.space(id, title: "Home")!
        let before = SpotlightEntry.tab(other, title: "Loading", address: "https://example.org/", space: "Home")!
        let after = SpotlightEntry.tab(other, title: "Example", address: "https://example.org/", space: "Home")!
        let added = SpotlightEntry.space(new, title: "Work")!
        let renamed = SpotlightEntry.changes(from: [kept, before], to: [kept, after, added])
        #expect(renamed.add == [after, added])
        #expect(renamed.remove.isEmpty)
        let closed = SpotlightEntry.changes(from: [kept, after], to: [kept])
        #expect(closed.add.isEmpty)
        #expect(closed.remove == [.tab(other)])
    }
}
