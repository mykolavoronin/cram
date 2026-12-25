import CoreGraphics
import Foundation

/// A site's own "new" address, a tile of Add once it is picked in Customize (after Dia's; not in Arc).
public struct SiteNewPage: Equatable, Sendable {
    /// Its name in `AppSettings.addMenuOrder`.
    public let key: String
    /// The product's own name, the same in every language.
    public let site: String
    public let url: String
    /// The page its icon is declared on, as the "new" address only sends on to another.
    public let home: String

    public static let all = [
        SiteNewPage(key: "sheets", site: "Google Sheets", url: "https://sheets.new", home: "https://docs.google.com/spreadsheets/"),
        SiteNewPage(key: "docs", site: "Google Docs", url: "https://docs.new", home: "https://docs.google.com/document/"),
        SiteNewPage(key: "meet", site: "Google Meet", url: "https://meet.new", home: "https://meet.google.com/"),
        SiteNewPage(key: "calendar", site: "Google Calendar", url: "https://cal.new", home: "https://calendar.google.com/"),
        SiteNewPage(key: "gmail", site: "Gmail", url: "https://mail.google.com/mail/?view=cm&fs=1", home: "https://mail.google.com/"),
        SiteNewPage(key: "notion", site: "Notion", url: "https://notion.new", home: "https://www.notion.so/"),
    ]
    public static func named(_ key: String) -> SiteNewPage? { all.first { $0.key == key } }

    /// What it makes, under its tile.
    public var makes: String {
        switch key {
        case "sheets": L10n.tr("Sheet")
        case "docs": L10n.tr("Doc")
        case "meet": L10n.tr("Meeting")
        case "calendar": L10n.tr("Event")
        case "gmail": L10n.tr("Email")
        default: L10n.tr("Page")
        }
    }
}

/// Add's tiles as Customize edits them: those that show, in their order, and the rest.
public struct AddTileList: Equatable, Sendable {
    /// Dia's limit.
    public static let limit = 8
    static let drawn = ["page", "chat", "note", "repeat", "task", "easel"]
    static let keys = drawn + SiteNewPage.all.map(\.key)

    public private(set) var shown: [String]
    public var rest: [String] { Self.keys.filter { !shown.contains($0) } }

    /// `order`: `AppSettings.addMenuOrder`, nil until Customize changed something; then the drawn ones but the hidden.
    /// A name this build doesn't know, or one listed twice, is left out.
    public init(order: [String]?, hidden: [String] = AddPaneMenu.hiddenAtFirst) {
        var seen: Set<String> = []
        shown = (order ?? Self.drawn.filter { !hidden.contains($0) }).filter { Self.keys.contains($0) && seen.insert($0).inserted }
    }

    public var isFull: Bool { shown.count >= Self.limit }

    /// At the end of those that show, while there is room.
    public mutating func add(_ key: String) {
        guard !isFull, rest.contains(key) else { return }
        shown.append(key)
    }

    /// Never the last of them.
    public mutating func remove(_ key: String) {
        guard shown.count > 1 else { return }
        shown.removeAll { $0 == key }
    }

    /// Drags `key` to the place `other` has.
    public mutating func move(_ key: String, to other: String) {
        guard key != other, let from = shown.firstIndex(of: key), let to = shown.firstIndex(of: other) else { return }
        shown.remove(at: from)
        shown.insert(key, at: to)
    }

    // MARK: Customize, in points: Dia's sheet in Add's width

    /// The bar with Reset, the title and Done, the line under it, and a row.
    public static let barHeight: CGFloat = 40, noteHeight: CGFloat = 24, rowHeight: CGFloat = 34
    /// The menu goes out to the left as Customize comes in from the right.
    public static let slide: Double = 0.25
    /// A row to its new place.
    public static let settle: Double = 0.18

    public struct Layout: Equatable, Sendable {
        /// The rows' frames by key, y down.
        public var rows: [String: CGRect] = [:]
        /// The rule and the heading over the rest; nil with nothing left to add.
        public var rule: CGFloat?, heading: CGRect?
        public var height: CGFloat = 0

        /// `shown` and `rest`: those of the two lists this window can offer.
        public init(shown: [String], rest: [String]) {
            let inset = AddPaneMenu.inset, wide = AddPaneMenu.width - 2 * inset
            var y = barHeight + noteHeight
            func place(_ keys: [String]) {
                for key in keys {
                    rows[key] = CGRect(x: inset, y: y, width: wide, height: rowHeight)
                    y += rowHeight
                }
            }
            place(shown)
            if !rest.isEmpty {
                y += AddPaneMenu.gap
                rule = y
                y += 1 + AddPaneMenu.gap
                heading = CGRect(x: inset, y: y, width: wide, height: AddPaneMenu.headingHeight)
                y += AddPaneMenu.headingHeight
                place(rest)
            }
            height = y + inset
        }
    }
}
