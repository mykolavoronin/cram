import CoreGraphics
import Foundation

/// Dia's card beside a sidebar tab (Settings ▸ Tabs ▸ "Tab card on hover", `AppSettings.tabHoverCard`): Cra's own, not
/// in Arc, on from the start (`AppSettings.adoptTabHoverCard`). The pointer rests on a tab row or a favorite, and a card
/// beside it shows the tab's full name and its site over a row of buttons for what its menu does most. Off, the row is Arc's: its ✕, and its name in a tip
/// after `TabTooltip.delay`.
public enum TabHoverCard {
    /// The most things the card of a tab of several lists; the tab's own card has them all.
    public static let partLimit = 6

    /// What the list is doing around the tab row under the pointer. The list reads it on every change of the hovered row,
    /// so it holds only what `opens` needs, and nothing that takes a lookup to find.
    public struct Row: Equatable, Sendable {
        public var renaming: Bool
        /// A tab or a link is being dragged.
        public var dragging: Bool
        /// A mouse button is down: the press may be the start of a drag.
        public var buttonDown: Bool
        /// The list scrolled less than 0.2 s ago: rows slide under a pointer that stays put.
        public var scrolling: Bool
        /// The tabs the row's menu acts on: two or more picked with ⌘/⇧-click, else 1.
        public var picks: Int
        /// The row gets Arc's Previews card (Gmail, Calendar, a site's recent pages), which wins.
        public var previewCard: Bool

        public init(renaming: Bool = false, dragging: Bool = false, buttonDown: Bool = false, scrolling: Bool = false,
                    picks: Int = 1, previewCard: Bool = false) {
            self.renaming = renaming
            self.dragging = dragging
            self.buttonDown = buttonDown
            self.scrolling = scrolling
            self.picks = picks
            self.previewCard = previewCard
        }
    }

    /// The tab a card acts on, read once as the card shows: what decides its buttons.
    public struct Tab: Equatable, Sendable {
        /// The tab is in the pinned section (a folder there too), not in Today.
        public var pinned: Bool
        /// The window's open tab.
        public var open: Bool
        /// The window has an open tab in the row's space to split with (the tab menu's Open in Split View).
        public var canSplit: Bool
        /// A Blank Window's tab: no pinned section, no favorites.
        public var blank: Bool
        /// Settings ▸ Max ▸ Ask on Page, and Apple Intelligence's model on this Mac (the app asks for the model only while
        /// the setting is on).
        public var askOnPage: Bool
        public var appleIntelligence: Bool
        /// Cra's chat is there to open beside the tab.
        public var chat: Bool
        /// A favorite's tile, not a row.
        public var favorite: Bool

        public init(pinned: Bool = false, open: Bool = false, canSplit: Bool = false, blank: Bool = false,
                    askOnPage: Bool = false, appleIntelligence: Bool = false, chat: Bool = false, favorite: Bool = false) {
            self.pinned = pinned
            self.open = open
            self.canSplit = canSplit
            self.blank = blank
            self.askOnPage = askOnPage
            self.appleIntelligence = appleIntelligence
            self.chat = chat
            self.favorite = favorite
        }
    }

    /// One of the card's buttons, left to right.
    public struct Slot: Equatable, Sendable {
        public enum Kind: String, Sendable { case pin, favorite, split, ask, chat
            /// A favorite of several things goes back to Recents.
            case recents
            /// A playing tab's (AppCard.Song).
            case previous, play, next
        }
        public var kind: Kind
        public var enabled: Bool
        public var symbol: String
        /// Its tip: the tab menu's or the menu bar's words.
        public var help: String

        public init(kind: Kind, enabled: Bool, symbol: String, help: String) {
            (self.kind, self.enabled, self.symbol, self.help) = (kind, enabled, symbol, help)
        }
    }

    /// Whether a pointer resting on `row` opens its card. Any tab row does, pinned, open or shown under a closed folder,
    /// while nothing else has the row or the pointer.
    public static func opens(setting: Bool, row: Row) -> Bool {
        setting && !row.renaming && !row.dragging && !row.buttonDown && !row.scrolling && row.picks < 2 && !row.previewCard
    }

    /// Dia's pushpin, bookmark, split and chat, in Cra's words, each saying what it would do to the tab where it is. Pin
    /// acts as ⌘D does and takes its title: Unpin Tab moves a pinned tab to Today, where the menu's Remove Pin archives
    /// it. Dia's bookmark is Add to Favorites, as Cra keeps bookmarks only for import and export; a pinned tab still gets
    /// it, and a favorite's tile offers to take it out. Split is the tab menu's: Add Split View on the open tab, Open in Split View on another while the window has an
    /// open tab in its space, dimmed where the menu leaves it out. Dia's chat sends the page to a cloud model, so Cra's
    /// last slot is Cra's own chat where there is one, else Ask on Page on the Mac's model, while it is on and the model is there.
    public static func buttons(for tab: Tab) -> [Slot] {
        var slots: [Slot] = []
        if tab.favorite {
            slots.append(Slot(kind: .favorite, enabled: !tab.blank, symbol: "star.slash", help: L10n.tr("Remove from Favorites")))
        } else if !tab.blank {
            slots.append(tab.pinned ? Slot(kind: .pin, enabled: true, symbol: "pin.slash", help: L10n.tr("Unpin Tab"))
                                    : Slot(kind: .pin, enabled: true, symbol: "pin", help: L10n.tr("Pin Tab")))
            slots.append(Slot(kind: .favorite, enabled: true, symbol: "star", help: L10n.tr("Add to Favorites")))
        }
        slots.append(Slot(kind: .split, enabled: tab.open || tab.canSplit, symbol: "rectangle.split.2x1",
                          help: tab.open ? L10n.tr("Add Split View") : L10n.tr("Open in Split View")))
        if tab.chat {
            slots.append(Slot(kind: .chat, enabled: true, symbol: "bubble.left", help: L10n.tr("Chat")))
        } else if tab.askOnPage, tab.appleIntelligence {
            slots.append(Slot(kind: .ask, enabled: true, symbol: "bubble.left", help: L10n.tr("Ask on Page")))
        }
        return slots
    }

    /// The one wide button under the list of a tab of several things, as Dia's: a pin, which makes the tab a favorite, and on
    /// the favorite's tile an arrow back, which returns it to Recents. (The arrow was seen on Elena's screenshot of 25 Dec
    /// 2026 but never pressed: that it is the pin's way back is Cra's reading.) None in a Blank Window.
    public static func partsButtons(for tab: Tab) -> [Slot] {
        if tab.blank { return [] }
        return [tab.favorite ? Slot(kind: .recents, enabled: true, symbol: "arrow.uturn.backward", help: L10n.tr("Move to Recents"))
                             : Slot(kind: .favorite, enabled: true, symbol: "pin", help: L10n.tr("Add to Favorites"))]
    }

    /// The line under the name: the page's site, as Dia 1.60's card shows it ("en.wikipedia.org" under "Arc (web browser)",
    /// a 2x capture of 5 Dec 2026), the host as Cra's URL pill shows it (LittleAddress: no `www.`, no port). Dia 1.60 shows
    /// it under a name of two lines too, and its card grows for it (`cardHeight`). A page with no host (a new tab, a file,
    /// an internal page) gets no line: no capture of Dia shows that case yet.
    public static func site(url: String) -> String? {
        LittleAddress.host(of: url)
    }

    /// The site's top below the card's top: `siteBaselineGap` under the top of the name's last line. The name and the site
    /// are both 13 pt and both labels draw their first line as far down from their top, so their baselines are as far apart.
    public static func siteTop(titleLines: Int, lineHeight: CGFloat) -> CGFloat {
        TabHoverCardMetrics.titleTop + CGFloat(titleLines - 1) * lineHeight + TabHoverCardMetrics.siteBaselineGap
    }

    /// The card's height: 108 pt for a name of one line and its site, a line more for a name of two, less without a site.
    public static func cardHeight(titleLines: Int, showsSite: Bool, lineHeight: CGFloat) -> CGFloat {
        TabHoverCardMetrics.height + CGFloat(titleLines - 1) * lineHeight - (showsSite ? 0 : TabHoverCardMetrics.siteBaselineGap)
    }

    /// The page's icon's middle below the card's top: the name's own middle, over one line or two.
    public static func iconMidY(titleLines: Int, lineHeight: CGFloat) -> CGFloat {
        TabHoverCardMetrics.titleTop + CGFloat(titleLines) * lineHeight / 2
    }

    /// The buttons' cells from the card's bottom left corner: equal widths in whole points, `buttonInset` in from the
    /// card's sides, what is left over in the gaps.
    public static func buttonFrames(count: Int, width: CGFloat) -> [CGRect] {
        guard count > 0 else { return [] }
        typealias M = TabHoverCardMetrics
        let room = width - 2 * M.buttonInset, n = CGFloat(count)
        let w = ((room - (n - 1) * M.buttonGap) / n).rounded(.down)
        let gap = count > 1 ? (room - n * w) / (n - 1) : 0
        return (0..<count).map { CGRect(x: M.buttonInset + CGFloat($0) * (w + gap), y: M.buttonInset, width: w, height: M.buttonHeight) }
    }

    /// Where the card hangs (screen points, y up). A row's card stands beside the sidebar, its top a little above the
    /// row's; a favorite tile's lies over the tile's lower corner. `right`: the sidebar is on the right, and all of it is
    /// mirrored. The card stays `windowInset` inside the window.
    public static func cardTopLeft(of host: CGRect, tile: Bool, sidebar: CGRect, right: Bool, card: CGSize, window: CGRect) -> CGPoint {
        typealias M = TabHoverCardMetrics
        let near = tile ? (right ? host.minX + M.tileOverlap.width : host.maxX - M.tileOverlap.width)
                        : (right ? sidebar.minX - M.sidebarGap : sidebar.maxX + M.sidebarGap)
        let top = tile ? host.minY + M.tileOverlap.height : host.maxY + M.rowRise
        return CGPoint(x: right ? near - card.width : near,
                       y: cardTop(wanted: top, height: card.height, windowMinY: window.minY, windowMaxY: window.maxY, inset: M.windowInset))
    }

    /// The card's top (screen points, y up) where it wants `wanted`, kept `inset` inside the window.
    public static func cardTop(wanted: CGFloat, height: CGFloat, windowMinY: CGFloat, windowMaxY: CGFloat, inset: CGFloat) -> CGFloat {
        max(min(wanted, windowMaxY - inset), windowMinY + inset + height)
    }
}

/// The card's size, its title and its buttons, from Elena's 2x recording of Dia (25 Dec 2026): 200 pt wide whatever the
/// name, 108 pt tall, 14 pt in from the sides; the page's 16 pt icon beside the name and the site under both, and the
/// buttons in filled cells of 58 x 37 pt, 8 pt in and 5 pt apart. (Dia 1.61's card, 168 to 198 pt wide with bare glyphs,
/// was the model before.)
public enum TabHoverCardMetrics {
    public static let width: CGFloat = 200
    public static let height: CGFloat = 108
    public static let corner: CGFloat = 12
    public static let ring: CGFloat = 1
    public static let titleInset: CGFloat = 14
    public static let titleTop: CGFloat = 14
    public static let titleSize: CGFloat = 13
    public static let titleLines = 2
    /// The page's icon, `titleInset` in from the left (TabHoverCard.iconMidY), and the room it takes before the name.
    public static let iconSize: CGFloat = 16
    public static let iconColumn: CGFloat = 23
    /// The site under the name and the icon: 13 pt regular, its baseline 21 pt under the name's last line's.
    public static let siteSize: CGFloat = 13
    public static let siteBaselineGap: CGFloat = 21
    public static let buttonInset: CGFloat = 8
    public static let buttonGap: CGFloat = 5
    public static let buttonHeight: CGFloat = 37
    /// The sidebar's glyph buttons' own corner (SidebarGlyphButton).
    public static let buttonCorner: CGFloat = 7
    public static let glyphSize: CGFloat = 14
    /// Beside a row: this far from the sidebar, and its top this far above the row's.
    public static let sidebarGap: CGFloat = 4
    public static let rowRise: CGFloat = 14
    /// Over a favorite's tile: this much of the tile's lower corner.
    public static let tileOverlap = CGSize(width: 6, height: 4)
    public static let windowInset: CGFloat = 6
}

/// The card of a tab of several things (Elena's 2x screenshot of Dia, 25 Dec 2026: 200 x 222 pt for three): each one's icon
/// and name over a grey line, a hairline between them, and one wide button.
public enum TabPartsCard {
    /// From one to the next, and the first one's top.
    public static let row: CGFloat = 57, top: CGFloat = 4
    /// The name's and the line's middle below the row's top.
    public static let nameMidY: CGFloat = 18.5, lineMidY: CGFloat = 39.5
    /// Under the last one, to the button or the card's edge.
    public static let gap: CGFloat = 2, end: CGFloat = 4
    public static let rule: CGFloat = 0.5

    public static func height(parts: Int, button: Bool) -> CGFloat {
        top + CGFloat(parts) * row + (button ? gap + TabHoverCardMetrics.buttonHeight + TabHoverCardMetrics.buttonInset : end)
    }

    /// The `index`th one's row from the card's bottom left corner, the first on top; the card is `height` high.
    public static func frame(_ index: Int, height: CGFloat) -> CGRect {
        CGRect(x: TabHoverCardMetrics.buttonInset, y: height - top - CGFloat(index + 1) * row,
               width: TabHoverCardMetrics.width - 2 * TabHoverCardMetrics.buttonInset, height: row)
    }

    /// The hairline over every row but the first.
    public static func ruleFrame(over index: Int, height: CGFloat) -> CGRect {
        CGRect(x: TabHoverCardMetrics.titleInset, y: frame(index, height: height).maxY - rule / 2,
               width: TabHoverCardMetrics.width - 2 * TabHoverCardMetrics.titleInset, height: rule)
    }
}

/// How the card comes and goes, measured on the same recording at 60 fps: 0.6 s after the pointer rests on a row and
/// 0.85 s on a favorite's tile, it fades in and grows from 93 % out of its corner by the row in 0.2 s, and it fades out in
/// 0.1 s. While one is up, the next tile's takes its place after 0.15 s, at once and without growing. A row's waits a
/// little longer (Cra's): the way to the card's buttons crosses the rows below.
public enum TabHoverCardMotion {
    public static let showDelay: Double = 0.6
    public static let tileShowDelay: Double = 0.85
    public static let tileMoveDelay: Double = 0.15
    public static let rowMoveDelay: Double = 0.25
    public static let openScale: CGFloat = 0.93
    public static let openDuration: Double = 0.2
    public static let closeDelay = FavoritePreviewMotion.closeDelay
    public static let closeScale: CGFloat = 1
    public static let closeDuration: Double = 0.1

    /// How long the pointer rests before a card shows. `up`: another one is showing.
    public static func delay(tile: Bool, up: Bool) -> Double {
        up ? (tile ? tileMoveDelay : rowMoveDelay) : (tile ? tileShowDelay : showDelay)
    }
}

/// The card's colours for the Mac's appearance. Dark: Toni's screenshot of Dia (30 Nov 2026), a #262626 card in a
/// #3C3C3C ring, the name #DEDEDE, with no shadow to see on a dark page; Dia 1.60's site line is
/// #9D9D9D (5 Dec 2026). Light, and the cells: Elena's recording (25 Dec 2026), where the glyphs are as dark as the name.
/// The dark cells, a dimmed glyph and a button's hover fill are Cra's.
public struct TabHoverCardTones: Equatable, Sendable {
    public typealias Ink = CaptureMenuTones.Ink

    public var fill: Ink
    public var ring: Ink
    public var title: Ink
    /// The site under the name.
    public var site: Ink
    public var glyph: Ink
    /// A button that can't act now (Open in Split View with nothing to split with), and a button under the pointer.
    public var glyphOff: Ink
    public var buttonHover: Ink
    /// A button's cell at rest.
    public var buttonFill: Ink
    /// The card's shadow (black at this opacity).
    public var shadow: Double

    /// `dark`: the Mac's appearance where the card shows.
    public init(dark: Bool) {
        if dark {
            fill = Ink(RGB(0x26 / 255, 0x26 / 255, 0x26 / 255))
            ring = Ink(RGB(0x3C / 255, 0x3C / 255, 0x3C / 255))
            title = Ink(RGB(0xDE / 255, 0xDE / 255, 0xDE / 255))
            site = Ink(RGB(0x9D / 255, 0x9D / 255, 0x9D / 255))
            glyph = Ink(RGB(0xDE / 255, 0xDE / 255, 0xDE / 255))
            glyphOff = Ink(RGB(0x9D / 255, 0x9D / 255, 0x9D / 255), 0.4)
            buttonHover = Ink(RGB(1, 1, 1), 0.08)
            buttonFill = Ink(RGB(1, 1, 1), 0.07)
            shadow = Design.Shadow.hoverCard.opacity
        } else {
            fill = Ink(RGB(0xFA / 255, 0xFA / 255, 0xFA / 255))
            ring = Ink(RGB(0, 0, 0), 0.1)
            title = Ink(RGB(0, 0, 0), 0.85)
            site = Ink(RGB(0, 0, 0), 0.55)
            glyph = Ink(RGB(0, 0, 0), 0.85)
            glyphOff = Ink(RGB(0, 0, 0), 0.2)
            buttonHover = Ink(RGB(0, 0, 0), 0.06)
            buttonFill = Ink(RGB(0, 0, 0), 0.06)
            shadow = Design.Shadow.hoverCard.opacity
        }
    }
}
