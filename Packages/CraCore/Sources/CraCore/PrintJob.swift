import CoreGraphics
import Foundation

/// What the print window (⌘P) asks for. Chromium makes the page into a PDF by it (`Page.printToPDF`), which is both the
/// preview and what the printer gets, so what is shown is what comes out.
public struct PrintJob: Equatable, Sendable {
    public enum Margins: String, CaseIterable, Sendable {
        case normal, narrow, none
        /// Inches, `Page.printToPDF`'s unit. Normal is Chrome's own default (1 cm).
        var inches: Double {
            switch self {
            case .normal: 0.4
            case .narrow: 0.2
            case .none: 0
            }
        }
        public var name: String {
            switch self {
            case .normal: L10n.tr("Normal")
            case .narrow: L10n.tr("Narrow")
            case .none: L10n.tr("None")
            }
        }
    }

    public struct Paper: Equatable, Sendable, Identifiable {
        public let id: String
        /// Points, portrait.
        public let size: CGSize
        /// "A4" and "Letter" are the names on the pack.
        public var name: String { id.isEmpty ? L10n.tr("Printer’s Own") : id }

        public init(id: String, size: CGSize) {
            self.id = id
            self.size = size
        }

        public static let all = [
            Paper(id: "A4", size: CGSize(width: 595, height: 842)), Paper(id: "A3", size: CGSize(width: 842, height: 1191)),
            Paper(id: "A5", size: CGSize(width: 420, height: 595)), Paper(id: "Letter", size: CGSize(width: 612, height: 792)),
            Paper(id: "Legal", size: CGSize(width: 612, height: 1008)), Paper(id: "Tabloid", size: CGSize(width: 792, height: 1224)),
        ]

        /// The paper macOS prints on now, by its size either way round: one of the known ones, or the printer's own.
        public static func matching(_ size: CGSize) -> Paper {
            let upright = CGSize(width: min(size.width, size.height), height: max(size.width, size.height))
            guard upright.width > 72, upright.height > 72 else { return all[0] }
            return all.first { abs($0.size.width - upright.width) < 3 && abs($0.size.height - upright.height) < 3 } ?? Paper(id: "", size: upright)
        }
    }

    public static let scales = [50, 75, 90, 100, 110, 125, 150, 200]
    public static let mostCopies = 99

    public var paper: Paper
    public var landscape = false
    public var margins = Margins.normal
    /// Per cent.
    public var scale = 100
    /// Colours and pictures behind the text, which take ink: off, as in Chrome.
    public var backgrounds = false
    /// The date, title, address and page numbers at the edges.
    public var headers = false
    /// What stands in the Pages field; empty is all of them.
    public var pages = ""
    public var copies = 1
    public var bothSides = false

    public init(paper: Paper) { self.paper = paper }

    /// The sheet as it lies: wide in landscape.
    public var sheet: CGSize { landscape ? CGSize(width: paper.size.height, height: paper.size.width) : paper.size }

    // MARK: Pages

    /// "1-3, 5" as ranges in order, joined where they meet; nil when it isn't one ("5-2", "a"). Empty text is no ranges: all pages.
    public static func ranges(_ text: String) -> [ClosedRange<Int>]? {
        let text = text.replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: ";", with: ",")
        if text.allSatisfy(\.isWhitespace) { return [] }
        var ranges: [ClosedRange<Int>] = []
        for part in text.split(separator: ",", omittingEmptySubsequences: false) {
            let ends = part.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard ends.count <= 2, ends.allSatisfy({ !$0.isEmpty && $0.count <= 5 && $0.utf8.allSatisfy { (48...57).contains($0) } }),
                  let first = Int(ends[0]), let last = Int(ends[ends.count - 1]), first >= 1, first <= last else { return nil }
            ranges.append(first...last)
        }
        return ranges.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { joined, next in
            if let last = joined.last, next.lowerBound <= last.upperBound + 1 {
                joined[joined.count - 1] = last.lowerBound...max(last.upperBound, next.upperBound)
            } else { joined.append(next) }
        }
    }

    /// What is wrong with the Pages field, nil when nothing is. `total`: the pages the whole page makes, once known.
    public func pagesProblem(total: Int?) -> String? {
        guard let ranges = Self.ranges(pages) else { return L10n.tr("Use page numbers like 1-3, 5") }
        guard let total, let last = ranges.last, last.upperBound > total else { return nil }
        return L10n.plural("There are only %lld pages", total)
    }

    // MARK: Chromium

    /// `Page.printToPDF`'s parameters. The whole page is always asked for: the pages wanted are taken from it (`picks`),
    /// so typing a range neither waits for Chromium nor fails while it is half typed.
    public var parameters: [String: Any] {
        let inch = 72.0, edge = headers ? max(margins.inches, 0.4) : margins.inches
        return ["landscape": landscape, "displayHeaderFooter": headers, "printBackground": backgrounds, "scale": Double(scale) / 100,
                "paperWidth": Double(paper.size.width) / inch, "paperHeight": Double(paper.size.height) / inch,
                "marginTop": edge, "marginBottom": edge, "marginLeft": margins.inches, "marginRight": margins.inches]
    }

    public var parametersJSON: String {
        (try? JSONSerialization.data(withJSONObject: parameters, options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    /// The PDF in a `Page.printToPDF` answer.
    public static func pdf(fromReply reply: String?) -> Data? {
        reply.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
            .flatMap { $0["data"] as? String }.flatMap { Data(base64Encoded: $0) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Whether another PDF is needed for `other`: the pages, copies and sides are the printer's.
    public func looksLike(_ other: PrintJob) -> Bool { parametersJSON == other.parametersJSON }

    /// The pages to print of `total`, from 0.
    public func picks(total: Int) -> [Int] {
        guard let ranges = Self.ranges(pages), !ranges.isEmpty else { return Array(0..<max(0, total)) }
        return ranges.flatMap { range in range.lowerBound > total ? [] : Array((range.lowerBound - 1)..<min(range.upperBound, total)) }
    }

    /// Sheets of paper, for the line by the button: "3 sheets of paper".
    public func sheets(total: Int) -> Int {
        let pages = picks(total: total).count
        return (bothSides ? (pages + 1) / 2 : pages) * copies
    }

    public static func fileName(title: String) -> String {
        let base = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return String((base.isEmpty ? L10n.tr("Page") : base).prefix(120)) + ".pdf"
    }
}

/// The print window's measures: Dia's and Arc's dialog card, with the page's preview on the left.
public enum PrintLook {
    public static let side: CGFloat = 268
    public static let inset: CGFloat = 20
    public static let row: CGFloat = 34

    /// The window's size on a browser window this big: a sheet's place over the page, never larger than what it hangs on.
    public static func size(over window: CGSize) -> CGSize {
        CGSize(width: min(920, max(600, window.width - 80)), height: min(680, max(460, window.height - 100)))
    }
}
