import CraCore
import Foundation
import Testing

/// What a tab holds: its pill, its card and what the chat reads.
struct TabContentsTests {
    private let a = UUID(), b = UUID(), c = UUID()
    private var panes: [TabContents.Pane] {
        [(id: a, title: "Lisbon hotels", address: "https://www.booking.com/lisbon"), (id: b, title: "Plan", address: Note.url(b)),
         (id: c, title: "Trip", address: "chat://\(c.uuidString)")]
    }

    @Test func aTabOfSeveralThingsIsOneRow() {
        #expect(TabStack.isOneRow(panes: 3, folded: false, addButton: true))
        #expect(TabStack.isOneRow(panes: 2, folded: true, addButton: false))
        // Arc's row, a cell for each pane.
        #expect(!TabStack.isOneRow(panes: 3, folded: false, addButton: false))
        #expect(!TabStack.isOneRow(panes: 1, folded: false, addButton: true))
    }

    @Test func itsIconsLieOneBehindTheOther() {
        let places = TabStack.places(5)
        #expect(places.count == TabPill.icons)
        #expect(places[0].center == TabStack.front && places[0].side == TabStack.card)
        #expect(places[1].center.x > places[0].center.x && places[1].side < places[0].side)
        #expect(places[0].lean > 0 && places[1].lean < 0)
        // Each card stays inside the picture, its corners too.
        for place in places {
            let turn = abs(place.lean) * .pi / 180, half = place.side / 2 * CGFloat(cos(turn) + sin(turn))
            #expect(place.center.x - half >= 0 && place.center.x + half <= TabStack.size.width)
            #expect(place.center.y - half >= 0 && place.center.y + half <= TabStack.size.height)
        }
        #expect(TabStack.places(0).isEmpty)
    }

    @Test func onAFavoritesTileItsIconsSpreadInTheMiddle() {
        for count in 1...3 {
            let places = TabStack.Tile.places(count)
            #expect(places.count == count)
            #expect(abs((places[0].center.x + places[count - 1].center.x) / 2 - TabStack.Tile.size.width / 2) < 0.001)
            for place in places {
                let turn = abs(place.lean) * .pi / 180, half = place.side / 2 * CGFloat(cos(turn) + sin(turn))
                #expect(place.center.x - half >= 0 && place.center.x + half <= TabStack.Tile.size.width)
                #expect(place.center.y - half >= 0 && place.center.y + half <= TabStack.Tile.size.height)
            }
        }
        #expect(TabStack.Tile.places(0).isEmpty && TabStack.Tile.places(9).count == TabPill.icons)
    }

    @Test func itsCardListsThemOverOneWideButton() {
        let height = TabPartsCard.height(parts: 3, button: true)
        #expect(height == 222)
        let rows = (0..<3).map { TabPartsCard.frame($0, height: height) }
        #expect(rows[0].maxY == height - TabPartsCard.top && rows[0].minY == rows[1].maxY && rows[1].minY == rows[2].maxY)
        let button = TabHoverCard.buttonFrames(count: 1, width: TabHoverCardMetrics.width)
        #expect(button == [CGRect(x: 8, y: 8, width: 184, height: 37)])
        #expect(rows[2].minY >= button[0].maxY)
        #expect(TabPartsCard.ruleFrame(over: 1, height: height).midY == rows[1].maxY)
        #expect(TabPartsCard.height(parts: 2, button: false) < TabPartsCard.height(parts: 2, button: true))
    }

    @Test func theButtonPinsItAndOnItsTileBringsItBack() {
        #expect(TabHoverCard.partsButtons(for: .init()).map(\.kind) == [.favorite])
        #expect(TabHoverCard.partsButtons(for: .init(pinned: true)).map(\.kind) == [.favorite])
        #expect(TabHoverCard.partsButtons(for: .init(favorite: true)).map(\.kind) == [.recents])
        #expect(TabHoverCard.partsButtons(for: .init(blank: true)).isEmpty)
    }

    @Test func eachPaneIsAThingOfItsKind() {
        let list = TabContents.list(panes, split: nil, selected: a)
        #expect(list.map(\.kind) == [.page, .note, .chat])
        #expect(list.allSatisfy { $0.onScreen && $0.read })
        #expect(TabContent.kind(of: "") == .empty)
        #expect(list[0].subtitle.contains("booking.com"))
    }

    @Test func aFoldedPaneIsStillInTheTab() {
        var split = SplitData()
        split.fold(a)
        let list = TabContents.list(panes, split: split, selected: b)
        #expect(list.map(\.onScreen) == [false, true, true])
        // The pill's front icons are what is on screen.
        #expect(TabContents.stacked(list).map(\.id) == [b, c, a])
        #expect(TabContents.stacked(list, limit: 2).map(\.id) == [b, c])
    }

    @Test func theChatReadsWhatItMay() {
        var split = SplitData()
        #expect(TabContents.forChat(TabContents.list(panes, split: split, selected: a), incognito: false).map(\.id) == [a, b])
        split.setRead(false, a, panes: [a, b, c])
        #expect(TabContents.forChat(TabContents.list(panes, split: split, selected: a), incognito: false).map(\.id) == [b])
        #expect(TabContents.forChat(TabContents.list(panes, split: split, selected: a), incognito: true).isEmpty)
        split.setRead(true, a, panes: [a, b, c])
        #expect(split.unread == nil)
        // One that left the split is forgotten.
        split.setRead(false, a, panes: [a, b, c])
        split.setRead(false, b, panes: [b, c])
        #expect(split.unread == [b])
    }

    @Test func openingAFoldedPaneFoldsOnlyWhatHasNoRoom() {
        let d = UUID(), all = [a, b, c, d]
        var split = SplitData()
        split.makeRoom(for: d, panes: all, limit: 4)
        #expect(split.minimized == nil)
        split.makeRoom(for: d, panes: all, limit: 3)
        #expect(split.minimized == [a])
        #expect(split.shownPanes(all, selected: d) == [b, c, d])
        // The opened one stays, also as the first.
        var other = SplitData()
        other.makeRoom(for: a, panes: all, limit: 2)
        #expect(other.shownPanes(all, selected: a) == [a, d])
    }

    @Test func typingFindsTabsAndNotesToAdd() {
        let tab = UUID(), note = UUID(), openNote = UUID()
        let tabs: [TabContents.Pane] = [(id: a, title: "Lisbon hotels", address: "https://www.booking.com/lisbon"),
                                        (id: tab, title: "Flights to Lisbon", address: "https://flights.example"),
                                        (id: openNote, title: "Lisbon food", address: Note.url(openNote))]
        let notes = [(id: note, title: "Lisbon list"), (id: openNote, title: "Lisbon food"), (id: b, title: "Lisbon plan")]
        let holding = TabContents.list(panes, split: nil, selected: a)
        #expect(TabContents.additions("", tabs: tabs, notes: notes, holding: holding).isEmpty)
        #expect(TabContents.additions(" ", tabs: tabs, notes: notes, holding: holding).isEmpty)
        let found = TabContents.additions("lisbon", tabs: tabs, notes: notes, holding: holding)
        // Neither what is in the tab, nor an open note a second time.
        #expect(found.map(\.address) == ["https://flights.example", Note.url(openNote), Note.url(note)])
        #expect(found.map(\.tab) == [tab, openNote, nil])
        #expect(TabContents.additions("lisbon flights", tabs: tabs, notes: notes, holding: holding).map(\.tab) == [tab])
        let many: [TabContents.Pane] = (0..<20).map { (id: UUID(), title: "Page \($0)", address: "https://example.com/\($0)") }
        #expect(TabContents.additions("page", tabs: many, notes: [], holding: []).count == TabContents.additionLimit)
    }

    @Test func colorAndReadingAreKeptAndOlderFilesHaveNone() throws {
        var split = SplitData()
        let plain = String(decoding: try JSONEncoder().encode(split), as: UTF8.self)
        #expect(!plain.contains("unread") && !plain.contains("color"))
        split.color = .green
        split.setRead(false, a, panes: [a])
        let back = try JSONDecoder().decode(SplitData.self, from: JSONEncoder().encode(split))
        #expect(back.color == .green && back.unread == [a])
        #expect(try JSONDecoder().decode(SplitData.self, from: Data(#"{"color": "plaid"}"#.utf8)).color == nil)
    }

    // MARK: The pill

    @Test func theCardsFanOutInTheRoomTheyHave() {
        for count in 1...4 {
            for open in [false, true] {
                let places = TabPill.places(count, open: open)
                #expect(places.count == min(count, TabPill.icons))
                #expect(places == places.sorted())
                #expect(places[0] >= 0 && places[places.count - 1] + TabPill.card <= TabPill.stackWidth(count) + 0.001)
            }
        }
        #expect(TabPill.places(2, open: true)[1] > TabPill.places(2, open: false)[1])
    }

    private func left(split: Bool, add: Bool = true, pill: Bool = true) -> [ToolbarComposition.Item] {
        ToolbarComposition(kind: .normal, inSplit: split, sidebarVisible: true, focusedPane: true, canGoBack: false, canGoForward: false,
                           isLoading: false, pinnedExtensions: [], addButton: add, tabPill: pill).left
    }

    @Test func thePillFollowsTheNavigation() {
        let navigation: [ToolbarComposition.Item] = [.back(enabled: false), .forward(enabled: false), .reload(loading: false, enabled: true)]
        #expect(left(split: true) == navigation + [.tabPill])
        #expect(left(split: false) == navigation + [.tabPill])
        #expect(left(split: true, pill: false) == navigation)
        #expect(left(split: true, add: false) == navigation)
    }

    @Test func theBarShowsTheLastFoldedOnes() {
        let ids = (0..<5).map { _ in UUID() }
        let bar = ToolbarComposition(kind: .normal, inSplit: false, sidebarVisible: true, focusedPane: true, canGoBack: false, canGoForward: false,
                                     isLoading: false, pinnedExtensions: [], addButton: true, minimized: ids).right
        #expect(bar.filter { if case .minimizedPane = $0 { true } else { false } } == ids.suffix(PanePicture.inBar).map(ToolbarComposition.Item.minimizedPane))
    }

    /// The pill at the window's left has no room for the menu to its left.
    @Test func theAddMenuOpensInsideTheWindow() {
        let screen = CGRect(x: 0, y: 0, width: 1600, height: 1000), window = CGRect(x: 200, y: 0, width: 1200, height: 900)
        let pill = CGRect(x: 420, y: 800, width: 80, height: 24), add = CGRect(x: 1300, y: 800, width: 57, height: 24)
        #expect(AddPaneMenu.frame(button: pill, height: 300, screen: screen, window: window).minX == pill.minX)
        #expect(AddPaneMenu.frame(button: add, height: 300, screen: screen, window: window).maxX == add.maxX)
    }

    /// Elena, 25 Dec 2026: "too much shadow", more like Dia and Arc. Thin lines carry the pill and a group's card.
    @Test func thePillAndTheGroupCardHaveThinEdges() {
        #expect(GroupCardEdge.width == 0.5 && GroupCardEdge.alpha == 0.15)
        #expect(TabPill.line == 0.5 && TabPill.lineAlpha <= GroupCardEdge.alpha, "the line outside the pill is the fainter one")
        #expect(TabPill.edgeAlpha(dark: true) < TabPill.edgeAlpha(dark: false))
    }
}
