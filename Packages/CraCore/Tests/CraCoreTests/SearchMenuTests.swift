import CoreGraphics
import CraCore
import Foundation
import Testing

/// The magnifying glass's menu (SearchMenu; Elena, 25 Dec 2026, as Dia).
@Suite struct SearchMenuTests {
    private func tabs(_ titles: [String], closed: Bool = false) -> [SearchMenu.Item] {
        titles.map { .init(closed ? .closed(UUID()) : .tab(UUID()), title: $0, url: "https://\($0.lowercased()).example/") }
    }
    private func names(_ rows: [SearchMenu.Row]) -> [String] {
        rows.map { row in
            switch row {
            case .heading(let t): "# " + t
            case .separator: "-"
            case .item(let i): i.title + (i.opensSubmenu ? " >" : "")
            }
        }
    }

    @Test func atRestFiveOfEachAndTheRestBesideThem() {
        let c = SearchMenu.Content(open: tabs(["A", "B"]), closed: tabs(["1", "2", "3", "4", "5", "6"], closed: true),
                                   history: [.init(.page("https://h.example/"), title: "H", url: "https://h.example/")], canAddFavorite: true)
        #expect(names(SearchMenu.rows(query: " ", c)) == ["# Open Tabs", "A", "B", "# Recently Closed", "1", "2", "3", "4", "5", "Show More >",
                                                         "-", "History >", "Bookmarks >"])
        #expect(names(SearchMenu.submenu(.closed, c)) == ["6", "-", "Show All"])
        #expect(names(SearchMenu.submenu(.bookmarks, c)) == ["Add to Favorites"])
        #expect(SearchMenu.submenu(.files, c).isEmpty)
    }

    @Test func nothingAtAllIsNoRowsAndNoLine() {
        #expect(SearchMenu.rows(query: "", .init()).isEmpty)
    }

    @Test func bookmarksAreTheFavoritesAndThePinnedTabs() {
        let c = SearchMenu.Content(favorites: tabs(["Mail"]), pinned: tabs(["Docs"]), canAddFavorite: true)
        #expect(names(SearchMenu.submenu(.bookmarks, c)) == ["Add to Favorites", "-", "# Favorites", "Mail", "# Pinned", "Docs"])
    }

    @Test func typingFindsEveryWordInTitleOrAddressAndEachPageOnce() {
        let open = [SearchMenu.Item(.tab(UUID()), title: "The café plan", url: "https://plan.example/")]
        let closed = [SearchMenu.Item(.closed(UUID()), title: "Plan B", url: "https://b.example/")]
        let history = [SearchMenu.Item(.page("https://plan.example/"), title: "The café plan", url: "https://plan.example/"),
                       .init(.page("https://airplane.example/"), title: "Wings", url: "https://airplane.example/"),
                       .init(.page("https://c.example/"), title: "Planets", url: "https://c.example/")]
        let c = SearchMenu.Content(open: open, closed: closed, history: history)
        // A title that starts with the word goes before an address that only has it inside.
        #expect(names(SearchMenu.rows(query: "PLAN", c)) == ["# Open Tabs", "The café plan", "# Recently Closed", "Plan B", "# History", "Planets", "Wings",
                                                            "-", "Search the web for “PLAN”"])
        #expect(names(SearchMenu.rows(query: "cafe plan", c)) == ["# Open Tabs", "The café plan", "-", "Search the web for “cafe plan”"])
    }

    @Test func withNoMatchReturnSearchesTheWeb() {
        let rows = SearchMenu.rows(query: " new shoes ", .init(open: tabs(["A"])))
        #expect(rows.first?.item?.target == .search("new shoes"))
        #expect(SearchMenu.step(from: nil, by: 1, in: rows) == 0)
    }

    @Test func arrowsPassHeadingsAndLinesAndGoRound() {
        let rows: [SearchMenu.Row] = [.heading("x"), .item(.init(.addToFavorites, title: "a")), .separator, .item(.init(.addToFavorites, title: "b"))]
        #expect(SearchMenu.step(from: nil, by: 1, in: rows) == 1)
        #expect(SearchMenu.step(from: 1, by: 1, in: rows) == 3)
        #expect(SearchMenu.step(from: 3, by: 1, in: rows) == 1)
        #expect(SearchMenu.step(from: 1, by: -1, in: rows) == 3)
        #expect(SearchMenu.step(from: nil, by: 1, in: [.separator]) == nil)
    }

    /// The recording: the first tab's row 76 pt under the panel's top, rows 37 apart, the heading after one 28 on.
    @Test func rowsStandWhereDiasDo() {
        let rows: [SearchMenu.Row] = [.heading("x"), .item(.init(.addToFavorites, title: "a")), .item(.init(.addToFavorites, title: "b")), .heading("y")]
        let l = SearchMenu.layout(rows, top: SearchMenu.fieldHeight, width: SearchMenu.width)
        #expect(l.frames.map(\.minY) == [48, 76, 113, 150])
        #expect(l.height == CGFloat(181))
    }

    @Test func aSubmenuStaysOnScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let panel = CGRect(x: 100, y: 200, width: 333, height: 500), row = CGRect(x: 106, y: 210, width: 321, height: 34)
        let size = CGSize(width: 260, height: 400)
        #expect(SearchMenu.submenuOrigin(row: row, panel: panel, size: size, screen: screen) == CGPoint(x: 431, y: 0))
        #expect(SearchMenu.submenuOrigin(row: row, panel: panel.offsetBy(dx: 500, dy: 0), size: size, screen: screen).x == 342)
        #expect(SearchMenu.origin(button: CGRect(x: 900, y: 700, width: 32, height: 32), size: panel.size, screen: screen) == CGPoint(x: 667, y: 195))
    }
}
