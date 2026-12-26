import CoreGraphics
import CraCore
import Foundation
import Testing

/// "Pinned" and "Recents" over a space's lists (Elena, 25 Dec 2026).
struct SidebarSectionsTests {
    @Test func pinnedHasANameOnlyWithSomethingInIt() {
        let none = SidebarSections.names(on: true, pinned: false, recents: true, blank: false)
        #expect(!none.pinned && none.recents)
        let both = SidebarSections.names(on: true, pinned: true, recents: true, blank: false)
        #expect(both.pinned && both.recents)
        let only = SidebarSections.names(on: true, pinned: true, recents: false, blank: false)
        #expect(only.pinned && !only.recents)
    }

    @Test func offOrInABlankWindowThereAreNone() {
        for (on, blank) in [(false, false), (true, true)] {
            let n = SidebarSections.names(on: on, pinned: true, recents: true, blank: blank)
            #expect(!n.pinned && !n.recents)
        }
    }

    /// Nothing pinned: everything above the first Recents tab pins, "Recents" itself too. Arc's line splits its room.
    @Test func aDropOnTheRecentsNamePins() {
        #expect(SidebarSections.pins(y: 30, pinnedBottom: 3, recentsTop: 31, named: true))
        #expect(!SidebarSections.pins(y: 31, pinnedBottom: 3, recentsTop: 31, named: true))
        #expect(SidebarSections.pins(y: 11, pinnedBottom: 3, recentsTop: 21, named: false))
        #expect(!SidebarSections.pins(y: 13, pinnedBottom: 3, recentsTop: 21, named: false))
    }

    @Test func aDropOnThePinnedNameGoesFirst() {
        #expect(SidebarSections.pinnedIndex(y: 10, firstRowTop: 32, count: 4) == 0)
        #expect(SidebarSections.pinnedIndex(y: 200, firstRowTop: 32, count: 4) == 4)
        #expect(SidebarSections.pinnedIndex(y: 200, firstRowTop: nil, count: 0) == 0)
    }

    @Test func foldedRecentsKeepTheOpenRow() {
        #expect(SidebarSections.listed([1, 2, 3], openRow: 2, folded: true) == [2])
        #expect(SidebarSections.listed([1, 2, 3], openRow: nil, folded: true).isEmpty)
        #expect(SidebarSections.listed([1, 2, 3], openRow: 9, folded: false) == [1, 2, 3])
    }

    @Test func aFoldedRecentsIsSaved() throws {
        let space = UUID()
        var prefs = WindowPrefs()
        #expect(prefs.collapsedRecentsSpaces.isEmpty)
        prefs.collapsedRecentsSpaces = [space]
        #expect(try JSONDecoder().decode(WindowPrefs.self, from: JSONEncoder().encode(prefs)).collapsedRecentsSpaces == [space])
    }

    @Test func onForEveryoneAndSavedWhenTurnedOff() throws {
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).sidebarSectionNames)
        var off = AppSettings()
        off.sidebarSectionNames = false
        #expect(try !JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(off)).sidebarSectionNames)
        #expect(UsageStats.reportedSettings.contains("sidebarSectionNames"))
    }

    /// Elena's recording of Dia, 25 Dec 2026, 18.50: the + stays beside the folded name, the pointer anywhere.
    @Test func foldedRecentsKeepsItsPlus() {
        #expect(SidebarSections.plusShows(named: true, folded: true, onSpacesCard: false))
        #expect(!SidebarSections.plusShows(named: true, folded: false, onSpacesCard: false))
        #expect(!SidebarSections.plusShows(named: false, folded: true, onSpacesCard: false))
        #expect(!SidebarSections.plusShows(named: true, folded: true, onSpacesCard: true))
    }

    /// "Pinned" folds with its own arrow, so the space's header needn't show.
    @Test func pinnedFoldsUnderItsNameWithoutTheHeader() {
        let hidden = SpaceHeaderVisibility(showSpaceHeader: false, showOnSingleSpace: true, spaceCount: 2)
        #expect(hidden.canCollapsePinned(standalone: false, named: true))
        #expect(hidden.pinnedCollapsed(stored: true, standalone: false, named: true))
        #expect(!hidden.pinnedCollapsed(stored: false, standalone: false, named: true))
        #expect(!hidden.pinnedCollapsed(stored: true, standalone: false))
    }

    @Test func foldedRecentsHasNoNewTabRow() {
        #expect(SidebarSections.newTabHasRow(folded: false, barOpen: false))
        #expect(!SidebarSections.newTabHasRow(folded: true, barOpen: false))
        #expect(SidebarSections.newTabHasRow(folded: true, barOpen: true))
    }
}
