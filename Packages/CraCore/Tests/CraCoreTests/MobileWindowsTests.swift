import Foundation
import Testing
@testable import CraCore

struct MobileWindowsTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func tab(_ name: String, at minute: Double = 0, incognito: Bool = false) -> MobileTab {
        MobileTab(url: "https://\(name).example", title: name, lastActive: start.addingTimeInterval(minute * 60), isIncognito: incognito)
    }

    private func document(_ tabs: [MobileTab], archived: [MobileTab] = []) -> MobileTabsDocument {
        MobileTabsDocument(tabs: tabs, selected: tabs.last?.id, archived: archived)
    }

    private func saved(_ a: [MobileTab], _ b: [MobileTab], archived: [MobileTab] = []) -> MobileWindows {
        MobileWindows(main: document(a, archived: archived),
                      file: .init(main: "a", others: [.init(id: "b", document: document(b))]))
    }

    /// Windows "a" (the main one) and "b", both on screen.
    private func two(_ a: [MobileTab], _ b: [MobileTab], archived: [MobileTab] = []) -> MobileWindows {
        var windows = saved(a, b, archived: archived)
        windows.connect("a", known: ["a", "b"])
        windows.connect("b", known: ["a", "b"])
        return windows
    }

    /// The first window after an update shows the tabs the app had, and a second starts empty.
    @Test func theFirstWindowHasTheTabsAndTheNextStartsEmpty() {
        let one = tab("one")
        var windows = MobileWindows(main: document([one]))
        windows.connect("a", known: ["a"])
        #expect(windows[window: "a"].tabs == [one])
        windows.connect("b", known: ["a", "b"])
        #expect(windows[window: "b"].tabs.isEmpty)
        #expect(windows[window: "a"].tabs == [one])
    }

    /// Reopened after a relaunch, whichever window comes first, each has its own tabs.
    @Test func windowsKeepTheirTabsAcrossALaunch() throws {
        let one = tab("one"), two = tab("two")
        let before = self.two([one], [two])
        #expect(before.main.archived.isEmpty)
        let file = try JSONDecoder().decode(MobileWindows.File.self, from: JSONEncoder().encode(before.file))
        var after = MobileWindows(main: before.main.forDisk, file: file)
        after.connect("b", known: ["a", "b"])
        after.connect("a", known: ["a", "b"])
        #expect(after[window: "a"].tabs == [one])
        #expect(after[window: "b"].tabs == [two])
        #expect(after[window: "b"].selected == two.id)
    }

    /// The archive is one: a tab closed in either window is in both windows' archive.
    @Test func theArchiveIsShared() {
        let one = tab("one"), two = tab("two"), old = tab("old")
        var windows = self.two([one], [two], archived: [old])
        windows[window: "b"].archive(two.id)
        #expect(windows[window: "a"].archived == [two, old])
        windows[window: "a"].restore(two.id, now: start)
        #expect(windows[window: "a"].tabs.map(\.id) == [one.id, two.id])
        #expect(windows[window: "b"].archived == [old])
        #expect(windows[window: "b"].tabs.isEmpty)
    }

    /// A window swiped away is only disconnected (iPadOS 27.3): its tabs are in the archive, the newest first, and its
    /// incognito ones are gone.
    @Test func aClosedWindowsTabsGoToTheArchive() {
        let one = tab("one"), older = tab("older", at: 1), newer = tab("newer", at: 2), old = tab("old")
        var windows = two([one], [older, newer, tab("private", at: 3, incognito: true)], archived: [old])
        windows.disconnect("b")
        #expect(windows[window: "a"].tabs == [one])
        #expect(windows[window: "a"].archived == [newer, older, old])
        #expect(windows.allTabs == [one])
    }

    /// iPadOS brings the window back ("Reopen Closed Window", or one it had put away): it has its tabs in their order,
    /// and they have left the archive. One reopened or removed in the meantime stays where it went.
    @Test func aWindowThatComesBackHasItsTabs() {
        let one = tab("one"), two = tab("two", at: 3), three = tab("three", at: 1), four = tab("four", at: 2), old = tab("old")
        var windows = self.two([one], [two, three, four], archived: [old])
        windows.disconnect("b")
        windows[window: "a"].restore(three.id, now: start)
        windows.connect("b", known: ["a", "b"])
        #expect(windows[window: "b"].tabs == [two, four])
        #expect(windows[window: "b"].selected == four.id)
        #expect(windows[window: "a"].tabs.map(\.id) == [one.id, three.id])
        #expect(windows[window: "a"].archived == [old])
    }

    /// Closing the main window leaves the other as the main one, with its own tabs and selection; the first can return.
    @Test func closingTheMainWindowMakesAnotherTheMainOne() {
        let one = tab("one"), two = tab("two")
        var windows = self.two([one], [two])
        windows.disconnect("a")
        #expect(windows.mainWindow == "b")
        #expect(windows.main.tabs == [two])
        #expect(windows.main.selected == two.id)
        #expect(windows.main.archived == [one])
        windows.connect("a", known: ["a", "b"])
        #expect(windows[window: "a"].tabs == [one])
        #expect(windows[window: "b"].tabs == [two])
        #expect(windows.main.archived.isEmpty)
    }

    /// Swiping the only window away is how people quit: its tabs are there when the app opens again, in the same window
    /// or, with iPadOS still listing the old one, a new one.
    @Test(arguments: ["a", "c"]) func theLastWindowsTabsWaitForTheNext(next: String) {
        let one = tab("one")
        var windows = MobileWindows(main: document([one]))
        windows.connect("a", known: ["a"])
        windows.disconnect("a")
        #expect(windows.main.archived.isEmpty)
        var relaunched = MobileWindows(main: windows.main.forDisk, file: windows.file)
        relaunched.connect(next, known: ["a", next])
        #expect(relaunched[window: next].tabs == [one])
        #expect(relaunched[window: next].selected == one.id)
    }

    /// Two windows swiped away one after the other: the last one's tabs are open the next time, the other's archived.
    @Test func quittingWithTwoWindows() {
        let one = tab("one"), two = tab("two")
        var windows = self.two([one], [two])
        windows.disconnect("a")
        windows.disconnect("b")
        var relaunched = MobileWindows(main: windows.main.forDisk, file: windows.file)
        relaunched.connect("b", known: ["a", "b"])
        #expect(relaunched[window: "b"].tabs == [two])
        #expect(relaunched[window: "b"].archived == [one])
        relaunched.connect("a", known: ["a", "b"])
        #expect(relaunched[window: "a"].tabs == [one])
        #expect(relaunched[window: "b"].archived.isEmpty)
    }

    /// Only one of two windows comes back at a launch: the other's tabs are in the archive, not out of sight.
    @Test func aWindowNotBackYetHasItsTabsInTheArchive() {
        let one = tab("one"), two = tab("two")
        for (first, shown, away) in [("a", one, two), ("b", two, one)] {
            var windows = saved([one], [two])
            windows.connect(first, known: ["a", "b"])
            #expect(windows.mainWindow == first)
            #expect(windows[window: first].tabs == [shown])
            #expect(windows[window: first].archived == [away])
        }
    }

    /// iPadOS forgot both windows: the main one's tabs open in the new one, the other's are archived for good.
    @Test func windowsForgottenWhileCraWasntRunning() {
        let one = tab("one"), two = tab("two")
        var windows = saved([one], [two])
        windows.connect("c", known: ["c"])
        #expect(windows[window: "c"].tabs == [one])
        #expect(windows[window: "c"].archived == [two])
        #expect(windows.others.isEmpty)
    }

    /// Told at last that a closed window won't return: nothing more is archived, and nothing twice.
    @Test func forgettingAClosedWindowKeepsItsTabsArchived() {
        let one = tab("one"), two = tab("two")
        var windows = self.two([one], [two])
        windows.disconnect("b")
        windows.close(["b"])
        #expect(windows.others.isEmpty)
        #expect(windows.main.archived == [two])
        windows.connect("b", known: ["a", "b"])
        #expect(windows[window: "b"].tabs.isEmpty)
    }

    /// An iPhone has one window, whatever iOS calls it this time: never an empty one beside the tabs.
    @Test func anIPhoneAlwaysShowsItsTabs() {
        let one = tab("one")
        var windows = MobileWindows(main: document([one]), file: .init(main: "a"))
        windows.connect("new", known: ["a", "new"], single: true)
        #expect(windows[window: "new"].tabs == [one])
    }

    /// "Open in New Window": the tab leaves its window, which shows the one beside it, and is on screen in the new one.
    @Test func aTabMovesToAnotherWindow() {
        let one = tab("one"), two = tab("two"), three = tab("three", incognito: true)
        var windows = self.two([one, three], [two])
        let later = start.addingTimeInterval(90)
        let moved = windows.move(three.id, to: "b", now: later)
        #expect(moved)
        #expect(windows[window: "a"].tabs == [one])
        #expect(windows[window: "a"].selected == one.id)
        #expect(windows[window: "b"].tabs.map(\.id) == [two.id, three.id])
        #expect(windows[window: "b"].selected == three.id)
        #expect(windows[window: "b"].selectedTab?.lastActive == later)
        #expect(windows[window: "b"].selectedTab?.isIncognito == true)
        #expect(windows.main.archived.isEmpty)
        #expect(windows.window(of: three.id) == "b")
    }

    /// A tab already there, one that is closed, or a window that is gone: nothing moves and nothing is lost.
    @Test func aMoveThatCantHappenChangesNothing() {
        let one = tab("one")
        var windows = two([one], [])
        let before = windows
        let moved = [windows.move(one.id, to: "a", now: start), windows.move(UUID(), to: "b", now: start),
                     windows.move(one.id, to: "gone", now: start)]
        #expect(moved == [false, false, false])
        #expect(windows == before)
    }

    /// A browser still winding down after its window closed doesn't bring its tabs back.
    @Test func aClosedWindowCantWrite() {
        let one = tab("one"), two = tab("two")
        var windows = self.two([one], [two])
        let last = windows[window: "b"]
        windows.disconnect("b")
        let before = windows
        windows[window: "b"] = last
        #expect(windows == before)
    }

    /// Incognito tabs are in neither file (`MobileTabsDocument.forDisk`), whichever window they are in.
    @Test func incognitoTabsAreNeverWritten() throws {
        let secret = tab("secret", incognito: true)
        let windows = two([tab("one")], [tab("two"), secret])
        let text = try #require(String(data: JSONEncoder().encode(windows.file), encoding: .utf8))
        #expect(!text.contains("secret"))
        #expect(windows.file.others.first?.document.selectedTab?.title == "two")
    }

    /// The app ended between the two files: a tab that had just moved is in one window, not both.
    @Test func aTabInBothFilesIsInOneWindow() {
        let one = tab("one"), two = tab("two")
        let windows = saved([one, two], [two])
        #expect(windows.allTabs == [one, two])
        #expect(windows[window: "b"].selected == nil)
    }

    @Test func exportHasEveryWindowsTabs() {
        let windows = two([tab("one")], [tab("two"), tab("secret", incognito: true)])
        #expect(windows.exportText == "one\nhttps://one.example\n\ntwo\nhttps://two.example")
    }

    /// A tab goes to a window of its own only where there can be one, and only from beside another.
    @Test func aLoneTabIsNotOfferedAWindow() {
        #expect(MobileNewWindow.offers(windows: true, tabs: 2))
        #expect(!MobileNewWindow.offers(windows: true, tabs: 1))
        #expect(!MobileNewWindow.offers(windows: false, tabs: 5))
    }
}
