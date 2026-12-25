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

    /// Windows "a" (the main one) and "b".
    private func two(_ a: [MobileTab], _ b: [MobileTab], archived: [MobileTab] = []) -> MobileWindows {
        MobileWindows(main: document(a, archived: archived),
                      file: .init(main: "a", others: [.init(id: "b", document: document(b))]))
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

    /// Closing a window archives its tabs, the newest first, and its incognito ones are gone.
    @Test func aClosedWindowsTabsGoToTheArchive() {
        let one = tab("one"), older = tab("older", at: 1), newer = tab("newer", at: 2), old = tab("old")
        var windows = two([one], [older, newer, tab("private", at: 3, incognito: true)], archived: [old])
        windows.close(["b"])
        #expect(windows.others.isEmpty)
        #expect(windows[window: "a"].tabs == [one])
        #expect(windows[window: "a"].archived == [newer, older, old])
    }

    /// Closing the main window leaves the other as the main one, with its own tabs and selection.
    @Test func closingTheMainWindowMakesAnotherTheMainOne() {
        let one = tab("one"), two = tab("two")
        var windows = self.two([one], [two])
        windows.close(["a"])
        #expect(windows.mainWindow == "b")
        #expect(windows.main.tabs == [two])
        #expect(windows.main.selected == two.id)
        #expect(windows.main.archived == [one])
    }

    /// Swiping the only window away is how people quit: its tabs are there when the app opens again, in a window with
    /// another name.
    @Test func theLastWindowsTabsWaitForTheNext() {
        let one = tab("one")
        var windows = MobileWindows(main: document([one]), file: .init(main: "a"))
        windows.close(["a"])
        #expect(windows.main.archived.isEmpty)
        windows.connect("c", known: ["c"])
        #expect(windows[window: "c"].tabs == [one])
        #expect(windows[window: "c"].selected == one.id)
    }

    /// Both windows swiped away before the app was told: the main window's tabs come back, the other's are archived.
    @Test func windowsClosedWhileCraWasntRunning() {
        let one = tab("one"), two = tab("two")
        var windows = self.two([one], [two])
        windows.connect("c", known: ["c"])
        #expect(windows[window: "c"].tabs == [one])
        #expect(windows[window: "c"].archived == [two])
        #expect(windows.others.isEmpty)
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
        windows.close(["b"])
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
        let windows = self.two([one, two], [two])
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
