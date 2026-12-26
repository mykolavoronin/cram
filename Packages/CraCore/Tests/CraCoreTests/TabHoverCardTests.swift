import CraCore
import CoreGraphics
import Foundation
import Testing

/// Settings ▸ Tabs ▸ "Tab card on hover", after Dia (Cra's own, not in Arc; the app turns it on once): a pointer resting
/// on a tab row or a favorite opens a card beside it with the tab's full name.
struct TabHoverCardTests {
    @Test func offByDefaultAndReported() throws {
        #expect(!AppSettings().tabHoverCard, "off until the app turns it on (adoptTabHoverCard)")
        #expect(UsageStats.reportedSettings.contains("tabHoverCard"), "reported like every switch")
        let decoder = JSONDecoder()
        #expect(try !decoder.decode(AppSettings.self, from: Data("{}".utf8)).tabHoverCard)
        #expect(try decoder.decode(AppSettings.self, from: Data(#"{"tabHoverCard": true}"#.utf8)).tabHoverCard, "kept once switched on")
    }

    @Test func opensOnlyOnAPlainRestingRow() {
        // Row holds nothing about the tab itself, so a pinned tab, the open one and one shown under a closed folder open
        // their cards as a Today tab does.
        let today = TabHoverCard.Row()
        #expect(TabHoverCard.opens(setting: true, row: today), "a tab row at rest")

        #expect(!TabHoverCard.opens(setting: false, row: today), "off: Arc's row")
        #expect(!TabHoverCard.opens(setting: true, row: TabHoverCard.Row(renaming: true)), "a rename takes the row")
        #expect(!TabHoverCard.opens(setting: true, row: TabHoverCard.Row(dragging: true)), "a drag is on")
        #expect(!TabHoverCard.opens(setting: true, row: TabHoverCard.Row(buttonDown: true)), "a press, which may start a drag")
        #expect(!TabHoverCard.opens(setting: true, row: TabHoverCard.Row(scrolling: true)), "the list scrolled less than 0.2 s ago")
        #expect(TabHoverCard.opens(setting: true, row: TabHoverCard.Row(picks: 1)), "one pick is the row itself")
        #expect(!TabHoverCard.opens(setting: true, row: TabHoverCard.Row(picks: 2)), "two or more picked: their menu acts on all of them")
        #expect(!TabHoverCard.opens(setting: true, row: TabHoverCard.Row(previewCard: true)), "a pinned tab's Previews card wins")
    }

    /// Elena's recording of Dia, 25 Dec 2026: beside the sidebar with its top 14 pt above the row's, or over a favorite's
    /// lower corner; inside the window, and mirrored for a sidebar on the right.
    @Test func cardHangsByItsRowOrTile() {
        let card = CGSize(width: TabHoverCardMetrics.width, height: TabHoverCardMetrics.height)
        #expect(card == CGSize(width: 200, height: 108))
        let window = CGRect(x: 0, y: 0, width: 1400, height: 900), sidebar = CGRect(x: 0, y: 0, width: 193, height: 900)
        func at(_ host: CGRect, tile: Bool = false, right: Bool = false) -> CGPoint {
            let bar = right ? CGRect(x: 1207, y: 0, width: 193, height: 900) : sidebar
            return TabHoverCard.cardTopLeft(of: host, tile: tile, sidebar: bar, right: right, card: card, window: window)
        }
        // Screen points, y up.
        #expect(at(CGRect(x: 9, y: 600, width: 178, height: 38)) == CGPoint(x: 197, y: 652))
        #expect(at(CGRect(x: 1215, y: 600, width: 178, height: 38), right: true) == CGPoint(x: 1003, y: 652))
        #expect(at(CGRect(x: 132, y: 800, width: 55, height: 41), tile: true) == CGPoint(x: 181, y: 804))
        #expect(at(CGRect(x: 1215, y: 800, width: 55, height: 41), tile: true, right: true) == CGPoint(x: 1021, y: 804))
        #expect(at(CGRect(x: 9, y: 860, width: 178, height: 38)).y == 894, "6 pt under the window's top")
        #expect(at(CGRect(x: 9, y: 10, width: 178, height: 38)).y == 114, "and 6 pt above its bottom")
    }

    /// 0.6 s on a row and 0.85 s on a tile; with a card up, the next one comes sooner.
    @Test func theNextCardComesSooner() {
        #expect(TabHoverCardMotion.delay(tile: false, up: false) == 0.6)
        #expect(TabHoverCardMotion.delay(tile: true, up: false) == 0.85)
        #expect(TabHoverCardMotion.delay(tile: true, up: true) == 0.15)
        #expect(TabHoverCardMotion.delay(tile: false, up: true) == 0.25)
        #expect(TabHoverCardMotion.openScale == 0.93 && TabHoverCardMotion.openDuration == 0.2 && TabHoverCardMotion.closeDuration == 0.1)
    }

    /// Dia's four buttons, as Cra's tab menu and ⌘D have them: Pin (Unpin moves the tab to Today, as ⌘D does, not the
    /// menu's Remove Pin, which archives), Add to Favorites for Dia's bookmark, Open in Split View (Add Split View on the
    /// open tab) and Ask on Page, on the Mac's own model, for Dia's cloud chat.
    @Test func buttonsFollowTheTabMenu() {
        typealias Slot = TabHoverCard.Slot
        let pin = Slot(kind: .pin, enabled: true, symbol: "pin", help: "Pin Tab")
        let favorite = Slot(kind: .favorite, enabled: true, symbol: "star", help: "Add to Favorites")
        let split = Slot(kind: .split, enabled: true, symbol: "rectangle.split.2x1", help: "Open in Split View")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: true)) == [pin, favorite, split], "a Today tab")
        var alone = split
        alone.enabled = false
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: false)) == [pin, favorite, alone],
                "no open tab in its space to split with: dimmed, where the menu leaves the row out")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(pinned: true, canSplit: true)).first
                == Slot(kind: .pin, enabled: true, symbol: "pin.slash", help: "Unpin Tab"), "a pinned tab")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(open: true)).last
                == Slot(kind: .split, enabled: true, symbol: "rectangle.split.2x1", help: "Add Split View"), "the open tab")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: true, blank: true)) == [split],
                "a Blank Window has no pinned section and no favorites")

        let ask = Slot(kind: .ask, enabled: true, symbol: "bubble.left", help: "Ask on Page")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: true, askOnPage: true, appleIntelligence: true))
                == [pin, favorite, split, ask], "Ask on Page on, and the model there: Dia's fourth slot")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: true, askOnPage: true, appleIntelligence: false))
                == [pin, favorite, split], "no model: hidden, as Max's features are")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: true, askOnPage: false, appleIntelligence: true))
                == [pin, favorite, split], "Ask on Page off")

        let chat = Slot(kind: .chat, enabled: true, symbol: "bubble.left", help: "Chat")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: true, askOnPage: true, appleIntelligence: true, chat: true))
                == [pin, favorite, split, chat], "Cra's chat takes Ask on Page's place")
        let remove = Slot(kind: .favorite, enabled: true, symbol: "star.slash", help: "Remove from Favorites")
        #expect(TabHoverCard.buttons(for: TabHoverCard.Tab(canSplit: true, chat: true, favorite: true)) == [remove, split, chat],
                "a favorite's tile: Dia's three")
    }

    /// Pin says what it would do to the tab where it is: a Today tab gets Pin Tab, a pinned one Unpin Tab. Both get
    /// Add to Favorites.
    @Test func pinAndFavoritesFollowWhereTheTabIs() {
        func pair(pinned: Bool) -> [String] {
            TabHoverCard.buttons(for: TabHoverCard.Tab(pinned: pinned, canSplit: true))
                .filter { $0.kind == .pin || $0.kind == .favorite }
                .map { "\($0.kind.rawValue) \($0.symbol) \($0.help)" }
        }
        #expect(pair(pinned: false) == ["pin pin Pin Tab", "favorite star Add to Favorites"], "neither pinned nor a favorite")
        #expect(pair(pinned: true) == ["pin pin.slash Unpin Tab", "favorite star Add to Favorites"],
                "a pinned tab can still become a favorite")
    }

    /// The page's site is under the name, in grey, its baseline 21 pt under the name's last line's, and a page with no host
    /// gets no line.
    @Test func siteLineIsTheHostUnderTheName() {
        #expect(TabHoverCard.site(url: "https://en.wikipedia.org/wiki/Arc_(web_browser)") == "en.wikipedia.org")
        #expect(TabHoverCard.site(url: "http://127.0.0.1:52011/page.html?n=one") == "127.0.0.1", "the host, without its port")
        #expect(TabHoverCard.site(url: "https://www.github.com/VictorKildahl/cra") == "github.com",
                "as the URL pill shows it, without www.")
        for url in ["", "about:blank", "file:///Users/someone/page.html", "chrome://settings"] {
            #expect(TabHoverCard.site(url: url) == nil, "no host, no line: \(url)")
        }
        // 16 pt is AppKit's line height for 13 pt SF, the name's and the site's.
        #expect(TabHoverCard.siteTop(titleLines: 1, lineHeight: 16) == 35)
        #expect(TabHoverCard.siteTop(titleLines: 2, lineHeight: 16) == 51)
        #expect(TabHoverCard.cardHeight(titleLines: 1, showsSite: true, lineHeight: 16) == 108)
        #expect(TabHoverCard.cardHeight(titleLines: 2, showsSite: true, lineHeight: 16) == 124, "one line taller")
        #expect(TabHoverCard.cardHeight(titleLines: 1, showsSite: false, lineHeight: 16) == 87, "no host, no line")
        #expect(TabHoverCardTones(dark: true).site == TabHoverCardTones.Ink(RGB(0x9D / 255, 0x9D / 255, 0x9D / 255)), "Dia's Dark card")
    }

    /// The page's icon is 16 pt, 14 pt in from the left, beside the middle of the name.
    @Test func iconSitsLeftOfTheNameAsInDia() {
        #expect(TabHoverCardMetrics.iconSize == 16)
        #expect(TabHoverCardMetrics.titleInset + TabHoverCardMetrics.iconColumn == 37, "the name starts 37 pt in")
        #expect(TabHoverCard.iconMidY(titleLines: 1, lineHeight: 16) == 22)
        #expect(TabHoverCard.iconMidY(titleLines: 2, lineHeight: 16) == 30)
    }

    /// The buttons sit in filled cells across the card: Dia's three are 58 x 37 pt, 5 pt apart, 8 pt in.
    @Test func buttonsShareTheCard() {
        #expect(TabHoverCard.buttonFrames(count: 3, width: 200)
                == [8, 71, 134].map { CGRect(x: $0, y: 8, width: 58, height: 37) })
        let four = TabHoverCard.buttonFrames(count: 4, width: 200)
        #expect(four.allSatisfy { $0.width == 42 })
        #expect(four.first?.minX == 8 && abs((four.last?.maxX ?? 0) - 192) < 0.001)
        #expect(TabHoverCard.buttonFrames(count: 1, width: 200) == [CGRect(x: 8, y: 8, width: 184, height: 37)])
        #expect(TabHoverCard.buttonFrames(count: 0, width: 200).isEmpty)
        // Under the site, with air between them.
        let siteBottom = TabHoverCard.siteTop(titleLines: 1, lineHeight: 16) + 16
        #expect(TabHoverCardMetrics.height - 8 - 37 - siteBottom == 12)
    }
}
