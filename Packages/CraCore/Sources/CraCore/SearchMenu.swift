import CoreGraphics
import Foundation

/// The menu under the magnifying glass in the sidebar's title row (Elena, 25 Dec 2026, as Dia): a field, the tabs in use,
/// the ones closed last, and the rest a pointer's rest away. Typing narrows it to what matches, and Return on nothing
/// that matches searches the web.
public enum SearchMenu {
    /// What a row opens beside itself.
    public enum Submenu: String, CaseIterable, Sendable { case open, closed, files, history, bookmarks }

    public enum Target: Hashable, Sendable {
        case tab(UUID)
        case closed(UUID)
        case page(String)
        case file(String)
        case submenu(Submenu)
        /// The page or Library page that has the whole list.
        case all(Submenu)
        case addToFavorites
        case search(String)
    }

    public struct Item: Equatable, Sendable {
        public var target: Target
        public var title: String
        /// The page's address, for its icon and to search in.
        public var url: String
        /// A second line: a file's age.
        public var detail: String?

        public init(_ target: Target, title: String, url: String = "", detail: String? = nil) {
            self.target = target
            self.title = title
            self.url = url
            self.detail = detail
        }

        public var opensSubmenu: Bool { if case .submenu = target { true } else { false } }
    }

    public enum Row: Equatable, Sendable {
        case heading(String)
        case item(Item)
        case separator

        public var item: Item? { if case .item(let i) = self { i } else { nil } }
    }

    /// What there is to list, each newest first.
    public struct Content: Equatable, Sendable {
        public var open: [Item]
        public var closed: [Item]
        public var files: [Item]
        public var history: [Item]
        public var favorites: [Item]
        public var pinned: [Item]
        /// The open tab can become a favorite.
        public var canAddFavorite: Bool

        public init(open: [Item] = [], closed: [Item] = [], files: [Item] = [], history: [Item] = [], favorites: [Item] = [],
                    pinned: [Item] = [], canAddFavorite: Bool = false) {
            self.open = open
            self.closed = closed
            self.files = files
            self.history = history
            self.favorites = favorites
            self.pinned = pinned
            self.canAddFavorite = canAddFavorite
        }
    }

    /// Rows a part shows before the rest goes behind Show More, and rows in a submenu.
    public static let most = 5
    public static let mostInSubmenu = 10

    public static func rows(query: String, _ c: Content) -> [Row] {
        let words = Self.words(query)
        guard !words.isEmpty else { return resting(c) }
        var seen = Set<String>()
        func part(_ title: String, _ items: [Item]) -> [Row] {
            // The same page open, closed and in history is one row, the first of them.
            let found = matching(words, items).filter { $0.url.isEmpty || seen.insert($0.url).inserted }.prefix(most)
            return found.isEmpty ? [] : [.heading(title)] + found.map(Row.item)
        }
        var rows = part(L10n.tr("Open Tabs"), c.open)
        rows += part(L10n.tr("Recently Closed"), c.closed)
        rows += part(L10n.tr("Files"), c.files.map { var i = $0; i.detail = nil; return i })
        rows += part(L10n.tr("History"), c.history)
        if !rows.isEmpty { rows.append(.separator) }
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        rows.append(.item(Item(.search(typed), title: L10n.tr("Search the web for “\(typed)”"))))
        return rows
    }

    private static func resting(_ c: Content) -> [Row] {
        var rows: [Row] = []
        func part(_ title: String, _ items: [Item], _ more: Submenu) {
            guard !items.isEmpty else { return }
            rows.append(.heading(title))
            rows += items.prefix(most).map(Row.item)
            if items.count > most { rows.append(.item(Item(.submenu(more), title: L10n.tr("Show More")))) }
        }
        part(L10n.tr("Open Tabs"), c.open, .open)
        part(L10n.tr("Recently Closed"), c.closed, .closed)
        let rest = [Submenu.files, .history, .bookmarks].filter { !submenu($0, c).isEmpty }
        if !rest.isEmpty, !rows.isEmpty { rows.append(.separator) }
        rows += rest.map { .item(Item(.submenu($0), title: title($0))) }
        return rows
    }

    public static func title(_ s: Submenu) -> String {
        switch s {
        case .open: L10n.tr("Open Tabs")
        case .closed: L10n.tr("Recently Closed")
        case .files: L10n.tr("Files")
        case .history: L10n.tr("History")
        case .bookmarks: L10n.tr("Bookmarks")
        }
    }

    /// The rows beside a row; none when there is nothing to put there, and the row stays away.
    public static func submenu(_ s: Submenu, _ c: Content) -> [Row] {
        func list(_ items: some Collection<Item>) -> [Row] { items.prefix(mostInSubmenu).map(Row.item) }
        func withAll(_ rows: [Row]) -> [Row] {
            rows.isEmpty ? [] : rows + [.separator, .item(Item(.all(s), title: L10n.tr("Show All")))]
        }
        switch s {
        case .open: return list(c.open.dropFirst(most))
        case .closed: return withAll(list(c.closed.dropFirst(most)))
        case .files: return withAll(Array(list(c.files).prefix(mostFiles)))
        case .history: return withAll(list(c.history))
        case .bookmarks:
            var parts: [[Row]] = []
            if c.canAddFavorite { parts.append([.item(Item(.addToFavorites, title: L10n.tr("Add to Favorites")))]) }
            if !c.favorites.isEmpty { parts.append([.heading(L10n.tr("Favorites"))] + list(c.favorites)) }
            if !c.pinned.isEmpty { parts.append([.heading(L10n.tr("Pinned"))] + list(c.pinned)) }
            // A line only under Add to Favorites; the headings part the rest.
            if c.canAddFavorite, parts.count > 1 { parts.insert([.separator], at: 1) }
            return parts.flatMap { $0 }
        }
    }

    /// Files stand taller, with their picture.
    static let mostFiles = 6

    // MARK: Matching

    private static func words(_ text: String) -> [String] { fold(text).split(whereSeparator: \.isWhitespace).map(String.init) }
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Items with every word in their title or address: the ones whose title starts a word with the first typed word
    /// come first, each kind in its own order.
    static func matching(_ words: [String], _ items: [Item]) -> [Item] {
        var starting: [Item] = [], other: [Item] = []
        for item in items {
            let title = fold(item.title)
            guard words.allSatisfy({ title.contains($0) || fold(item.url).contains($0) }) else { continue }
            let starts = title.split { !$0.isLetter && !$0.isNumber }.contains { $0.hasPrefix(words[0]) }
            if starts { starting.append(item) } else { other.append(item) }
        }
        return starting + other
    }

    // MARK: Keys

    /// The row ↑ and ↓ go to from `row`, past headings and lines, round the ends; nil with nothing to pick.
    public static func step(from row: Int?, by delta: Int, in rows: [Row]) -> Int? {
        let picks = rows.indices.filter { rows[$0].item != nil }
        guard !picks.isEmpty else { return nil }
        guard let row, let at = picks.firstIndex(of: row) else { return delta > 0 ? picks.first : picks.last }
        return picks[((at + delta) % picks.count + picks.count) % picks.count]
    }

    // MARK: Look, measured on Elena's recording (25 Dec 2026, 13.47.16; 2 px = 1 pt)

    public static let width: CGFloat = 333
    public static let submenuWidth: CGFloat = 260
    public static let corner: CGFloat = Design.Radius.menu
    public static let fieldHeight: CGFloat = 48
    public static let rowHeight: CGFloat = 34
    public static let fileRowHeight: CGFloat = 62
    public static let rowGap: CGFloat = 3
    public static let titleSize: CGFloat = 13
    /// Headings, and a file's age.
    public static let headingSize: CGFloat = 11
    public static let fieldSize: CGFloat = 17
    public static let keysSize: CGFloat = 15
    public static let rowCorner: CGFloat = Design.Radius.menuRow
    public static let headingHeight: CGFloat = 25
    public static let separatorHeight: CGFloat = 7
    /// Around the rows, and between the panel's edge and a highlight.
    public static let inset: CGFloat = 6
    public static let iconCentre: CGFloat = 24
    public static let titleX: CGFloat = 40
    /// Under the button, and how far a submenu overlaps the panel it opens beside.
    public static let gap: CGFloat = 5
    public static let submenuOverlap: CGFloat = 2
    /// The pointer's rest on a row before its submenu opens.
    public static let submenuDelay: TimeInterval = 0.2

    /// Each row's place under `top`, and where the panel ends.
    public static func layout(_ rows: [Row], top: CGFloat, width: CGFloat) -> (frames: [CGRect], height: CGFloat) {
        var y = top
        let frames = rows.map { row -> CGRect in
            let h: CGFloat = switch row {
            case .heading: headingHeight
            case .separator: separatorHeight
            case .item(let i): i.detail == nil ? rowHeight : fileRowHeight
            }
            defer { y += h + rowGap }
            return CGRect(x: inset, y: y, width: width - 2 * inset, height: h)
        }
        return (frames, y - (rows.isEmpty ? 0 : rowGap) + inset)
    }

    /// The panel's lower left corner on screen: under the button from its left edge, kept in `screen`.
    public static func origin(button: CGRect, size: CGSize, screen: CGRect) -> CGPoint {
        let x = max(screen.minX, min(button.minX, screen.maxX - size.width))
        return CGPoint(x: x, y: max(screen.minY, button.minY - gap - size.height))
    }

    /// A submenu's lower left corner: right of its row's panel with its first row level with that row, on the left when
    /// the screen ends there, and moved up as far as it takes to stay on screen.
    public static func submenuOrigin(row: CGRect, panel: CGRect, size: CGSize, screen: CGRect) -> CGPoint {
        let right = panel.maxX - submenuOverlap
        let x = right + size.width <= screen.maxX ? right : max(screen.minX, panel.minX + submenuOverlap - size.width)
        return CGPoint(x: x, y: max(screen.minY, min(row.maxY + inset, screen.maxY) - size.height))
    }
}
