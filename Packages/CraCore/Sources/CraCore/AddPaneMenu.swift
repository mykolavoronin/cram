import CoreGraphics
import Foundation

/// The menu under the toolbar's Add button (not in Arc, after Dia's): what can open beside the page in front. A new
/// page, note or easel, then the notes written last, then the space's open tabs.
public enum AddPaneMenu {
    public enum Item: Equatable, Sendable {
        case page, newNote, newEasel, note(UUID), tab(UUID)
        /// The chat's command and Autopilot's two, in the app only once they are registered under these ids.
        case chat, schedule, autopilot
        /// A site's own "new" page (SiteNewPage), by its key.
        case site(String)

        public var actionID: String? {
            switch self {
            case .chat: "openChat"
            case .schedule: "autopilotSchedule"
            case .autopilot: "autopilot"
            default: nil
            }
        }

        /// A tile's name in `AppSettings.addMenuHidden`; nil for a row.
        public var tileKey: String? {
            switch self {
            case .page: "page"
            case .chat: "chat"
            case .newNote: "note"
            case .schedule: "repeat"
            case .autopilot: "task"
            case .newEasel: "easel"
            case .site(let key): key
            case .note, .tab: nil
            }
        }

        /// A tile's drawn picture; nil for a row, and for a site's tile, which wears the site's icon.
        public var icon: PartIcon? {
            switch self {
            case .page: .page
            case .chat: .chat
            case .newNote: .note
            case .schedule: .repeat
            case .autopilot: .task
            case .newEasel: .easel
            case .note, .tab, .site: nil
            }
        }
    }

    public struct Row: Equatable, Sendable {
        public var item: Item
        public var title: String
        public init(_ item: Item, _ title: String) { (self.item, self.title) = (item, title) }
    }

    public struct Section: Equatable, Sendable {
        /// nil over the tiles.
        public var heading: String?
        public var rows: [Row]
        public init(_ heading: String?, _ rows: [Row]) { (self.heading, self.rows) = (heading, rows) }
    }

    public typealias Entry = (id: UUID, title: String, url: String)

    public static let noteLimit = 3, tabLimit = 6

    /// The tiles left out until they are picked behind the "…" (`AppSettings.addMenuHidden`).
    public static let hiddenAtFirst = ["easel"]

    /// The tile of that name in `AddTileList`.
    public static func row(_ key: String) -> Row? {
        switch key {
        case "page": Row(.page, L10n.tr("Page"))
        case "chat": Row(.chat, L10n.tr("Chat"))
        case "note": Row(.newNote, L10n.tr("Note"))
        case "repeat": Row(.schedule, L10n.tr("Repeat"))
        case "task": Row(.autopilot, L10n.tr("Task"))
        case "easel": Row(.newEasel, L10n.tr("Easel"))
        default: SiteNewPage.named(key).map { Row(.site(key), $0.makes) }
        }
    }

    /// The tiles that show, in the order picked in Customize, and never none. No note, easel, chat or task is made in an
    /// incognito window, as it would stay on the Mac: a page alone there.
    public static func tiles(order: [String]? = nil, hidden: [String], incognito: Bool, hasAction: (String) -> Bool = { _ in false }) -> [Row] {
        let page = Row(.page, L10n.tr("Page"))
        guard !incognito else { return [page] }
        let shown = AddTileList(order: order, hidden: hidden).shown.compactMap(row).filter { $0.item.actionID.map(hasAction) ?? true }
        return shown.isEmpty ? [page] : shown
    }

    /// `tabs`: the space's tabs in sidebar order; `panes`: those showing now. A note open in a tab is listed as that
    /// tab.
    public static func sections(tabs: [Entry], panes: Set<UUID>, notes: [(id: UUID, title: String)], incognito: Bool,
                                order: [String]? = nil, hidden: [String] = hiddenAtFirst, hasAction: (String) -> Bool = { _ in false }) -> [Section] {
        let new = tiles(order: order, hidden: hidden, incognito: incognito, hasAction: hasAction)
        let open = Set(tabs.compactMap { Note.id(fromURL: $0.url) })
        let recent = incognito ? [] : notes.filter { !open.contains($0.id) }.prefix(noteLimit).map { Row(.note($0.id), $0.title) }
        let others = tabs.filter { !panes.contains($0.id) && !$0.url.isEmpty }.prefix(tabLimit).map { Row(.tab($0.id), $0.title) }
        return [Section(nil, new), Section(L10n.tr("Recent Notes"), Array(recent)), Section(L10n.tr("Open Tabs"), Array(others))]
            .filter { !$0.rows.isEmpty }
    }

    // MARK: Layout, in points

    /// What is new stands in tiles, five to a row with the "…" under them; notes and open tabs are rows under a heading each. Dia's Add,
    /// measured on Elena's recording of 25 Dec 2026: tiles 84 by 76, shade corners 8, the pill 57 by 24.
    public static let tile = CGSize(width: 74, height: 78), columns = 5
    public static let rowHeight: CGFloat = 32, headingHeight: CGFloat = 26, inset: CGFloat = 10
    public static let width: CGFloat = 2 * inset + CGFloat(columns) * tile.width
    /// The strip under the tiles that holds the "…".
    public static let moreHeight: CGFloat = 16
    /// Above and below the rule over a heading.
    public static let gap: CGFloat = 6
    /// A tile's picture at its own size, and its top in the tile.
    public static let picture = PartIcon.board, pictureTop: CGFloat = 4
    /// From the button's bottom edge to the menu.
    public static let drop: CGFloat = 6
    /// Under the pointer a tile's picture leans, grows and rises this much, on `Design.Motion.quick`.
    public static let lean: Double = 5, growth: Double = 1.12, rise: Double = 2

    public struct Layout: Equatable, Sendable {
        /// Each item's frame, the tiles first, y down from the menu's top.
        public var items: [CGRect] = []
        /// Each heading's frame and the rule over it.
        public var headings: [CGRect] = [], rules: [CGFloat] = []
        public var height: CGFloat = 0
        /// The "…" under the tiles.
        public var more = CGRect.zero

        public init(counts: [Int]) {
            var y = inset
            for (section, count) in counts.enumerated() {
                if section == 0 {
                    for n in 0..<count {
                        items.append(CGRect(x: inset + CGFloat(n % columns) * tile.width, y: y + CGFloat(n / columns) * tile.height,
                                            width: tile.width, height: tile.height))
                    }
                    y += CGFloat((count + columns - 1) / columns) * tile.height
                    more = CGRect(x: width / 2 - 16, y: y, width: 32, height: moreHeight)
                    y += moreHeight
                } else {
                    y += gap
                    rules.append(y)
                    y += 1 + gap
                    headings.append(CGRect(x: inset, y: y, width: width - 2 * inset, height: headingHeight))
                    y += headingHeight
                    for _ in 0..<count {
                        items.append(CGRect(x: inset, y: y, width: width - 2 * inset, height: rowHeight))
                        y += rowHeight
                    }
                }
            }
            height = y + inset
        }

        /// The item an arrow key goes to from `item` (nil: none is picked yet): along the tiles with ← →, down and up
        /// a tile row or a row at a time, stopping at either end.
        public func step(from item: Int?, dx: Int, dy: Int) -> Int? {
            guard !items.isEmpty else { return nil }
            guard let item, items.indices.contains(item) else { return dx + dy < 0 ? items.count - 1 : 0 }
            if dy == 0 {
                let next = item + dx
                return items.indices.contains(next) && items[next].minY == items[item].minY ? next : item
            }
            let from = items[item]
            // The nearest line that way, and on it the item nearest above or below.
            let beyond = items.indices.filter { dy > 0 ? items[$0].minY > from.minY : items[$0].minY < from.minY }
            guard let line = beyond.map({ items[$0].minY }).min(by: { abs($0 - from.minY) < abs($1 - from.minY) }) else { return item }
            return beyond.filter { items[$0].minY == line }.min { abs(items[$0].midX - from.midX) < abs(items[$1].midX - from.midX) }
        }
    }

    /// The menu's frame on screen (y up): under the button, right edges level, inside the screen. From a button too near
    /// `window`'s left edge for that (the tab's pill), left edges level.
    public static func frame(button: CGRect, height: CGFloat, screen: CGRect, window: CGRect? = nil) -> CGRect {
        let left = button.maxX - width < (window?.minX ?? -.infinity)
        let x = max(screen.minX + inset, min(left ? button.minX + width : button.maxX, screen.maxX - inset) - width)
        return CGRect(x: x, y: max(screen.minY + inset, button.minY - drop - height), width: width, height: height)
    }
}
