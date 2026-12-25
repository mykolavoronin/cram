import CoreGraphics
import CraCore
import Foundation
import Testing

/// Add's Customize (after Dia's; not in Arc): which tiles show and in what order, sites' own "new" pages among them.
struct AddTileListTests {
    @Test func untouchedItIsTheDrawnTilesButTheHidden() {
        #expect(AddTileList(order: nil).shown == ["page", "chat", "note", "repeat", "task"])
        #expect(AddTileList(order: nil, hidden: []).shown.last == "easel")
        #expect(AddTileList(order: nil).rest == ["easel", "sheets", "docs", "meet", "calendar", "gmail", "notion"])
    }

    @Test func aPickedOneGoesToTheEndUpToEight() {
        var list = AddTileList(order: nil)
        for key in ["sheets", "easel", "notion", "gmail"] { list.add(key) }
        #expect(list.shown == ["page", "chat", "note", "repeat", "task", "sheets", "easel", "notion"])
        #expect(list.isFull)
        #expect(list.rest.contains("gmail"))
        list.add("page")
        #expect(list.shown.count == AddTileList.limit)
    }

    @Test func theLastOneStays() {
        var list = AddTileList(order: ["note", "docs"])
        list.remove("note")
        list.remove("docs")
        #expect(list.shown == ["docs"])
    }

    @Test func draggedToAnothersPlace() {
        var list = AddTileList(order: ["page", "note", "docs", "meet"])
        list.move("page", to: "docs")
        #expect(list.shown == ["note", "docs", "page", "meet"])
        list.move("meet", to: "note")
        #expect(list.shown == ["meet", "note", "docs", "page"])
        list.move("easel", to: "note")
        #expect(list.shown == ["meet", "note", "docs", "page"])
    }

    @Test func aNameItDoesNotKnowIsLeftOut() {
        #expect(AddTileList(order: ["gone", "note", "note", "docs"]).shown == ["note", "docs"])
    }

    @Test func theMenuAndTheNewTabFollowTheOrder() {
        let order = ["docs", "note", "page", "chat"]
        #expect(AddPaneMenu.tiles(order: order, hidden: [], incognito: false).map(\.item) == [.site("docs"), .newNote, .page])
        #expect(AddPaneMenu.tiles(order: order, hidden: [], incognito: false).map(\.title) == ["Doc", "Note", "Page"])
        #expect(AddPaneMenu.tiles(order: order, hidden: [], incognito: true).map(\.item) == [.page])
        #expect(AddPaneMenu.tiles(order: ["chat"], hidden: [], incognito: false).map(\.item) == [.page])
        #expect(NewTabTiles.tiles(order: order, hidden: [], incognito: false).map(\.item) == [.site("docs"), .newNote])
    }

    @Test func everySiteHasItsAddressAndTile() {
        for page in SiteNewPage.all {
            #expect(page.url.hasPrefix("https://") && URL(string: page.home)?.host != nil)
            #expect(AddPaneMenu.Item.site(page.key).tileKey == page.key)
            #expect(AddPaneMenu.row(page.key)?.title == page.makes)
        }
    }

    @Test func theOrderIsKept() throws {
        #expect(AppSettings().addMenuOrder == nil)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).addMenuOrder == nil)
        var settings = AppSettings()
        settings.addMenuOrder = ["docs", "page"]
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).addMenuOrder == ["docs", "page"])
    }

    @Test func rowsStandUnderOneAnother() throws {
        let layout = AddTileList.Layout(shown: ["page", "note"], rest: ["docs"])
        let page = try #require(layout.rows["page"]), note = try #require(layout.rows["note"]), docs = try #require(layout.rows["docs"])
        let heading = try #require(layout.heading)
        #expect(note.minY == page.maxY)
        #expect(heading.minY > note.maxY && docs.minY == heading.maxY)
        #expect(layout.height == docs.maxY + AddPaneMenu.inset)
        #expect(AddTileList.Layout(shown: ["page"], rest: []).heading == nil)
    }

    /// More tiles than the bar has room for: as many as fit, not none.
    @Test func aNarrowBarShowsTheFirstOfMany() {
        #expect(NewTabTiles.frames(count: 8, width: 766).count == 7)
        #expect(NewTabTiles.frames(count: 8, width: 1000).count == 8)
        #expect(NewTabTiles.frames(count: 8, width: 300).isEmpty)
    }
}
