import CoreGraphics
import CraCore
import Foundation
import Testing

/// The toolbar's Add button (after Dia's; not in Arc): what its menu offers, where it all stands, and its setting.
struct AddPaneMenuTests {
    private func entry(_ url: String, _ title: String) -> AddPaneMenu.Entry { (id: UUID(), title: title, url: url) }

    @Test func newThingsThenNotesThenOpenTabs() {
        let front = entry("https://a.example/", "A"), other = entry("https://b.example/", "B"), empty = entry("", "New")
        let openNote = UUID(), closedNote = UUID()
        let note = entry(Note.url(openNote), "Open note")
        let sections = AddPaneMenu.sections(tabs: [front, other, empty, note], panes: [front.id],
                                            notes: [(id: openNote, title: "Open note"), (id: closedNote, title: "Closed")], incognito: false)
        #expect(sections.map { $0.rows.map(\.title) } == [["Page", "Note"], ["Closed"], ["B", "Open note"]])
        #expect(sections.map { $0.heading != nil } == [false, true, true])
        #expect(sections[1].rows[0].item == .note(closedNote))
        #expect(sections[2].rows[0].item == .tab(other.id))
    }

    @Test func atMostAFewOfEach() {
        let tabs = (0..<20).map { entry("https://\($0).example/", "\($0)") }
        let sections = AddPaneMenu.sections(tabs: tabs, panes: [], notes: (0..<9).map { (id: UUID(), title: "n\($0)") }, incognito: false)
        #expect(sections.dropFirst().map(\.rows.count) == [AddPaneMenu.noteLimit, AddPaneMenu.tabLimit])
    }

    /// A note or an easel stays on the Mac, so an incognito window offers neither.
    @Test func incognitoAddsPagesAndTabsOnly() {
        let sections = AddPaneMenu.sections(tabs: [entry("https://b.example/", "B")], panes: [], notes: [(id: UUID(), title: "n")],
                                            incognito: true, hasAction: { _ in true })
        #expect(sections.map { $0.rows.map(\.title) } == [["Page"], ["B"]])
    }

    /// The chat's command and Autopilot's two are listed once they are registered.
    @Test func chatRepeatAndTaskOnlyWhereTheyAre() {
        #expect(AddPaneMenu.tiles(hidden: [], incognito: false, hasAction: { $0 == "autopilotSchedule" }).map(\.item)
                == [.page, .newNote, .schedule, .newEasel])
        #expect(AddPaneMenu.tiles(hidden: AddPaneMenu.hiddenAtFirst, incognito: false, hasAction: { _ in true }).map(\.title)
                == ["Page", "Chat", "Note", "Repeat", "Task"])
    }

    /// Behind the "…" a tile is hidden and shown again; the menu never ends up without one.
    @Test func tilesAreChosen() throws {
        #expect(AddPaneMenu.toggled("easel", hidden: ["easel"]) == [])
        #expect(AddPaneMenu.toggled("note", hidden: ["easel"]) == ["easel", "note"])
        #expect(AddPaneMenu.tiles(hidden: ["page"], incognito: false).map(\.item) == [.newNote, .newEasel])
        #expect(AddPaneMenu.tiles(hidden: ["page", "note", "easel"], incognito: false).map(\.item) == [.page])
        #expect(AddPaneMenu.tiles(hidden: ["page"], incognito: true).map(\.item) == [.page])
        #expect(AppSettings().addMenuHidden == ["easel"])
        var settings = AppSettings()
        settings.addMenuHidden = []
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).addMenuHidden == [])
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).addMenuHidden == ["easel"])
    }

    @Test func tilesThenRows() {
        let layout = AddPaneMenu.Layout(counts: [6, 2])
        let i = AddPaneMenu.inset, tile = AddPaneMenu.tile
        #expect(layout.items.count == 8 && layout.headings.count == 1 && layout.rules.count == 1)
        #expect(layout.items[3].origin == CGPoint(x: i + 3 * tile.width, y: i))
        #expect(layout.items[5].origin == CGPoint(x: i, y: i + tile.height))
        #expect(layout.more.minY == layout.items[5].maxY && layout.rules[0] > layout.more.maxY && layout.headings[0].minY > layout.rules[0])
        #expect(layout.items[6].minY == layout.headings[0].maxY)
        #expect(layout.height == layout.items[7].maxY + i)
        #expect(AddPaneMenu.Layout(counts: [3]).height == 2 * i + tile.height + AddPaneMenu.moreHeight)
    }

    @Test func arrowKeysWalkTilesAndRows() {
        let layout = AddPaneMenu.Layout(counts: [3, 2])
        #expect(layout.step(from: nil, dx: 0, dy: 1) == 0)
        #expect(layout.step(from: nil, dx: 0, dy: -1) == 4)
        #expect(layout.step(from: 0, dx: 1, dy: 0) == 1)
        #expect(layout.step(from: 2, dx: 1, dy: 0) == 2)
        #expect(layout.step(from: 2, dx: 0, dy: 1) == 3)
        #expect(layout.step(from: 3, dx: 0, dy: 1) == 4)
        #expect(layout.step(from: 4, dx: 0, dy: 1) == 4)
        #expect(layout.step(from: 0, dx: 0, dy: -1) == 0)
        #expect(AddPaneMenu.Layout(counts: []).step(from: nil, dx: 0, dy: 1) == nil)
    }

    @Test func itHangsUnderTheButtonOnScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1400, height: 900)
        let frame = AddPaneMenu.frame(button: CGRect(x: 1200, y: 800, width: 60, height: 26), height: 200, screen: screen)
        #expect(frame.maxX == 1260 && frame.maxY == 800 - AddPaneMenu.drop && frame.width == AddPaneMenu.width)
        let low = AddPaneMenu.frame(button: CGRect(x: 20, y: 100, width: 60, height: 26), height: 200, screen: screen)
        #expect(low.minX == AddPaneMenu.inset && low.minY == AddPaneMenu.inset)
    }

    // MARK: The button

    private func bar(_ kind: ToolbarComposition.Kind = .normal, split: Bool = false, focused: Bool = true, add: Bool = true) -> [ToolbarComposition.Item] {
        ToolbarComposition(kind: kind, inSplit: split, sidebarVisible: true, focusedPane: focused, canGoBack: false, canGoForward: false,
                           isLoading: false, pinnedExtensions: [], addButton: add).right
    }

    @Test func itTakesAddSplitViewsPlace() {
        #expect(bar() == [.extensions, .add])
        #expect(bar(add: false) == [.extensions, .addSplit])
        #expect(bar(split: true) == [.extensions, .add, .splitOptions, .minimizePane, .closePane])
        #expect(bar(split: true, focused: false) == [.closePane])
        #expect(bar(.developer).last == .add)
        // Nothing to add beside with no page.
        #expect(bar(.noTab) == [.extensions, .addSplit])
        #expect(bar(.emptyPane, split: true) == [.closePane])
    }

    @Test func onUntilSwitchedOff() throws {
        #expect(AppSettings().showAddButton)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).showAddButton)
        var off = AppSettings()
        off.showAddButton = false
        #expect(try !JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(off)).showAddButton)
        #expect(UsageStats.reportedSettings.contains("showAddButton"))
        #expect(SettingsIndex.entries.contains { $0.title == "Show the Add button" })
    }
}
