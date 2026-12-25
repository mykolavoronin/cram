@testable import CraCore
import Testing

/// Arc for macOS, Nov 2023: a link clicked again in another app brings back the Little Window that has it, and the Dock
/// icon's menu shows and hides all of them.
struct LittleWindowReuseTests {
    typealias Window = LittleWindowReuse.Window
    let link = "https://example.com/post?id=1"

    @Test func theSameLinkComesBack() {
        let other = Window(opened: "https://other.example/", shown: "https://other.example/", wentOn: false)
        let mine = Window(opened: link, shown: link, wentOn: false)
        #expect(LittleWindowReuse.pick(link, in: [mine, other]) == 0)
        #expect(LittleWindowReuse.pick(link, in: [mine, other, mine]) == 2)
        #expect(LittleWindowReuse.pick(link, in: [other]) == nil)
        #expect(LittleWindowReuse.pick(link, in: []) == nil)
    }

    /// A short link is known by itself while its window still shows where it led.
    @Test func aRedirectedLinkComesBackUntilThePageGoesOn() {
        let short = "https://t.example/x"
        #expect(LittleWindowReuse.pick(short, in: [Window(opened: short, shown: link, wentOn: false)]) == 0)
        #expect(LittleWindowReuse.pick(short, in: [Window(opened: short, shown: link, wentOn: true)]) == nil)
        #expect(LittleWindowReuse.pick(link, in: [Window(opened: short, shown: link, wentOn: true)]) == 0)
        #expect(LittleWindowReuse.pick(link, in: [Window(opened: nil, shown: link, wentOn: false)]) == 0)
    }

    /// Another profile's page isn't the same page, and a window on another desktop stays there.
    @Test func onlyAWindowThatFits() {
        #expect(LittleWindowReuse.pick(link, in: [Window(opened: link, shown: link, wentOn: false, profileFits: false)]) == nil)
        #expect(LittleWindowReuse.pick(link, in: [Window(opened: link, shown: link, wentOn: false, withinReach: false)]) == nil)
    }

    @Test func addressesAreCompared() {
        #expect(LittleWindowReuse.same("HTTPS://Example.com", "https://example.com/"))
        #expect(!LittleWindowReuse.same("https://example.com/A", "https://example.com/a"))
        #expect(!LittleWindowReuse.same("https://example.com/#a", "https://example.com/#b"))
        #expect(!LittleWindowReuse.same("https://example.com/?a", "https://example.com/?b"))
    }

    /// An empty Little Window is nobody's page: a new one never brings it back.
    @Test func anEmptyWindowIsNoPage() {
        for empty in ["", "about:blank"] {
            #expect(LittleWindowReuse.pick(empty, in: [Window(opened: empty, shown: empty, wentOn: false)]) == nil)
        }
    }

    @Test func theDockListsWhatThereIsToDo() {
        #expect(LittleWindowDockRow.rows(shown: 0, hidden: 0) == [])
        #expect(LittleWindowDockRow.rows(shown: 2, hidden: 0) == [.hideAll])
        #expect(LittleWindowDockRow.rows(shown: 0, hidden: 2) == [.showAll])
        #expect(LittleWindowDockRow.rows(shown: 1, hidden: 1) == [.showAll, .hideAll])
        #expect(LittleWindowDockRow.allCases.map(\.title) == ["Show All Little Windows", "Hide All Little Windows"])
    }
}
