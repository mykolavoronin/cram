import CoreGraphics
import Foundation

/// One thing in a tab: a pane on screen or folded to a picture. A tab with several is a split; a lone tab holds itself.
public struct TabContent: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case page, chat, note, easel, empty }

    public var id: UUID
    public var kind: Kind
    public var title: String
    public var address: String
    /// Not folded to a picture (MinimizedPanes).
    public var onScreen: Bool
    /// The chat may read it.
    public var read: Bool

    public init(id: UUID, title: String, address: String, onScreen: Bool = true, read: Bool = true) {
        self.id = id
        kind = Self.kind(of: address)
        self.title = title
        self.address = address
        self.onScreen = onScreen
        self.read = read
    }

    public static func kind(of address: String) -> Kind {
        if address.isEmpty || address == "about:blank" { return .empty }
        if address.hasPrefix("chat://") { return .chat }
        if Note.id(fromURL: address) != nil { return .note }
        if Easel.id(fromURL: address) != nil { return .easel }
        return .page
    }

    /// Under the title in the tab's card.
    public var subtitle: String {
        switch kind {
        case .page: AppSettings.siteKey(for: address).map(IDNDisplay.host) ?? address
        case .chat: L10n.tr("Chat")
        case .note: L10n.tr("Note")
        case .easel: L10n.tr("Easel")
        case .empty: L10n.tr("Empty")
        }
    }

    /// A page, a note or an easel can be read; the chat itself and an empty pane have nothing to give it.
    public var isReadable: Bool { kind != .chat && kind != .empty }
}

/// What a tab holds, as one list for its pill, its card and the chat (after Dia's; not in Arc).
public enum TabContents {
    /// The most things in one tab, folded ones counted. On screen it is still the split's own limit (SplitPaneLimit).
    public static let limit = 12

    public typealias Pane = (id: UUID, title: String, address: String)

    /// `panes` in their order, seen with `selected` open; `split` is nil for a lone tab.
    public static func list(_ panes: [Pane], split: SplitData?, selected: UUID) -> [TabContent] {
        let shown = Set(split?.shownPanes(panes.map(\.id), selected: selected) ?? panes.map(\.id))
        return panes.map {
            TabContent(id: $0.id, title: $0.title, address: $0.address, onScreen: shown.contains($0.id),
                       read: split?.unread?.contains($0.id) != true)
        }
    }

    /// What the chat reads: nothing of an incognito tab.
    public static func forChat(_ contents: [TabContent], incognito: Bool) -> [TabContent] {
        incognito ? [] : contents.filter { $0.read && $0.isReadable }
    }

    /// The things whose icons the pill stacks, front first: those on screen, then the folded ones.
    public static func stacked(_ contents: [TabContent], limit: Int = TabPill.icons) -> [TabContent] {
        Array((contents.filter(\.onScreen) + contents.filter { !$0.onScreen }).prefix(limit))
    }

    /// Every word typed is somewhere in the title or the address.
    public static func matches(_ query: String, title: String, address: String) -> Bool {
        query.split(whereSeparator: \.isWhitespace).allSatisfy {
            title.localizedStandardContains($0) || address.localizedStandardContains($0)
        }
    }

    /// Something the tab's card can add to it.
    public struct Addition: Identifiable, Equatable, Sendable {
        public var title: String
        public var address: String
        /// An open tab to move in; nil opens the address.
        public var tab: UUID?
        /// Why it is offered ("Same site"), for a related page.
        public var reason: String?
        public var id: String { tab?.uuidString ?? address }

        public init(title: String, address: String, tab: UUID? = nil, reason: String? = nil) {
            (self.title, self.address, self.tab, self.reason) = (title, address, tab, reason)
        }
    }

    public static let additionLimit = 5

    /// Open tabs, then notes, that match what was typed and aren't in the tab yet. Nothing before something is typed.
    public static func additions(_ query: String, tabs: [Pane], notes: [(id: UUID, title: String)], holding: [TabContent]) -> [Addition] {
        guard query.contains(where: { !$0.isWhitespace }) else { return [] }
        let held = Set(holding.map(\.id)), addresses = Set(holding.map(\.address))
        let open = Set(tabs.map(\.address))
        let fromTabs = tabs.filter { !held.contains($0.id) && !$0.address.isEmpty && matches(query, title: $0.title, address: $0.address) }
            .map { Addition(title: $0.title, address: $0.address, tab: $0.id) }
        let fromNotes = notes.map { Addition(title: $0.title, address: Note.url($0.id)) }
            .filter { !addresses.contains($0.address) && !open.contains($0.address) && matches(query, title: $0.title, address: "") }
        return Array((fromTabs + fromNotes).prefix(additionLimit))
    }
}

extension SplitData {
    /// Whether the chat reads `pane`; `panes` are the split's own, so one that left it is forgotten.
    public mutating func setRead(_ read: Bool, _ pane: UUID, panes: [UUID]) {
        let left = (unread ?? []).filter { $0 != pane && panes.contains($0) } + (read ? [] : [pane])
        unread = left.isEmpty ? nil : left
    }

    /// `pane` joins folded.
    public mutating func fold(_ pane: UUID) {
        minimized = (minimized ?? []).filter { $0 != pane } + [pane]
    }

    /// `opened` shows beside at most `limit` - 1 others: past that the first ones on screen fold.
    public mutating func makeRoom(for opened: UUID, panes: [UUID], limit: Int) {
        let shown = shownPanes(panes, selected: opened)
        for pane in shown.filter({ $0 != opened }).prefix(max(0, shown.count - max(1, limit))) { fold(pane) }
    }
}

/// The line round an open group's card in the sidebar.
public enum GroupCardEdge {
    public static let width: CGFloat = 0.5, alpha: CGFloat = 0.15
}

/// The tab's pill in the toolbar: its name and its things' icons stacked as small cards, which fan out under the pointer.
public enum TabPill {
    public static let icons = 3
    public static let height: CGFloat = 24, side: CGFloat = 8, gap: CGFloat = 6
    /// An icon's card, and the site's icon on it.
    public static let card: CGFloat = 18, icon: CGFloat = 12, cardRadius: CGFloat = 5
    /// From one card to the next, at rest and under the pointer.
    public static let step: CGFloat = 8, fanned: CGFloat = 13
    /// The cards lean in turn, in degrees.
    public static let lean: [Double] = [-5, 4, -3]
    public static let nameWidth: CGFloat = 130
    /// No shadow: a light edge inside and a faint dark line outside (Elena's Dia screenshots, 25 Dec 2026). A dark bar's
    /// light edge is fainter.
    public static let edge: CGFloat = 1, line: CGFloat = 0.5, lineAlpha: CGFloat = 0.1
    public static func edgeAlpha(dark: Bool) -> CGFloat { dark ? 0.14 : 0.8 }
    /// A bar narrower than this shows the icons alone.
    public static let roomForName: CGFloat = 520

    /// The pill keeps room for the fanned cards, so nothing beside it moves.
    public static func stackWidth(_ count: Int) -> CGFloat {
        card + CGFloat(max(0, min(count, icons) - 1)) * fanned
    }

    /// The left edge of each card, front card first, from the stack's left edge.
    public static func places(_ count: Int, open: Bool) -> [CGFloat] {
        let count = min(count, icons), step = open ? fanned : self.step
        let start = open ? 0 : (stackWidth(count) - card - CGFloat(max(0, count - 1)) * step) / 2
        return (0..<count).map { start + CGFloat($0) * step }
    }
}

/// A tab of several things as one sidebar row: its things' icons in the favicon's place, on leaning cards one behind the
/// other, and one name (after Dia's, Elena's screenshots of 25 Dec 2026; Arc cuts the row into a cell per pane).
public enum TabStack {
    /// Whether a split of `panes` reads as one row: with the Add button on, or with something folded away. Else it is Arc's.
    public static func isOneRow(panes: Int, folded: Bool, addButton: Bool) -> Bool {
        panes > 1 && (folded || addButton)
    }

    /// Dia's front card is 17 pt with a 10 pt icon, the next show 5 pt past its right edge.
    public static let card: CGFloat = 17, icon: CGFloat = 11
    /// How far right of the front card each one's middle is.
    public static let steps: [CGFloat] = [0, 3.5, 5.5]
    /// Degrees, front card first, a positive one leaning left.
    public static let lean: [Double] = [6, -7, -14]
    /// Each card behind is this much smaller.
    public static let shrink: CGFloat = 0.94
    /// The picture's size, with room for the corners of leaning cards, and the front card's middle in it. That middle lies
    /// `lead` before a favicon's, which leaves the cards behind room before the name; the names of all rows start in one line.
    public static let size = CGSize(width: 32, height: 24), front = CGPoint(x: 12, y: 12), lead: CGFloat = 1.5

    public struct Place: Equatable, Sendable {
        public var center: CGPoint, side: CGFloat, lean: Double
    }

    /// The same on a favorite's tile, where there is room to spread (Elena's 2x screenshots of Dia, 25 Dec 2026): 15 pt cards,
    /// 10 pt and then 8 pt apart, all of them in the tile's middle.
    public enum Tile {
        public static let card: CGFloat = 15, icon: CGFloat = 10
        public static let steps: [CGFloat] = [0, 10, 18]
        public static let lean: [Double] = [7, -5, -15]
        public static let size = CGSize(width: 40, height: 22)

        public static func places(_ count: Int) -> [Place] {
            let count = min(max(0, count), TabPill.icons)
            guard count > 0 else { return [] }
            let start = (size.width - steps[count - 1]) / 2
            return (0..<count).map { Place(center: CGPoint(x: start + steps[$0], y: size.height / 2), side: card, lean: lean[$0]) }
        }
    }

    /// The cards, front first.
    public static func places(_ count: Int) -> [Place] {
        (0..<min(max(0, count), TabPill.icons)).map {
            Place(center: CGPoint(x: front.x + steps[$0], y: front.y), side: card * CGFloat(pow(Double(shrink), Double($0))), lean: lean[$0])
        }
    }
}

/// The card under the pill, on Dia's measures (Elena's pictures of 25 Dec 2026): 380 wide, rows 74 apart, pages 45 x 57.
public enum TabCard {
    public static let width: CGFloat = 380, inset: CGFloat = 22, edge: CGFloat = 12
    public static let thumbnail = CGSize(width: 45, height: 57), thumbnailRadius: CGFloat = 6
    public static let row: CGFloat = 74, listHeight: CGFloat = 238
    public static let search: CGFloat = 36, button: CGFloat = 28
    public static let swatch: CGFloat = 18, swatchPitch: CGFloat = 26
    /// Under the pointer a row's page leans and grows this much.
    public static let lean: Double = -3, growth: Double = 1.05
    /// Its inks: fills under the pointer, hairlines, and how strongly the tab's color washes the card.
    public enum Tone {
        public static let hover = 0.06, buttonHover = 0.08, hairline = 0.12, field = 0.15, dash = 0.22, focus = 0.6
        public static let wash = 0.16, blank = 0.05, tile = 0.35, tileText = 0.6, iconShadow = 0.18, folded = 0.75
    }
}
