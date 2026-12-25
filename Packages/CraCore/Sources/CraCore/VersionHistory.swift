import Foundation

/// What one version brought: an entry of CHANGELOG.md, which the app carries and the GitHub release is written from
/// (docs/cram-releases.md, "The version history"). The notes themselves are in English in every language.
public struct VersionNotes: Equatable, Sendable, Identifiable {
    public struct Item: Equatable, Sendable {
        /// The bold name it starts with, without its full stop: "Notes".
        public let title: String?
        /// The rest, or all of it without a name.
        public let text: String
        /// The SF Symbol on the feature's tile. The GitHub release leaves it out.
        public let symbol: String?

        public init(title: String?, text: String, symbol: String?) { (self.title, self.text, self.symbol) = (title, text, symbol) }
    }

    public enum Kind: String, CaseIterable, Sendable {
        case new = "New", better = "Better", fixed = "Fixed", goodToKnow = "Good to know"

        public var title: String {
            switch self {
            case .new: L10n.lookup(L10n.key("New features heading"), english: "New")
            case .better: L10n.lookup(L10n.key("Better heading"), english: "Better")
            case .fixed: L10n.lookup(L10n.key("Fixed heading"), english: "Fixed")
            case .goodToKnow: L10n.tr("Good to know")
            }
        }
    }

    public struct Section: Equatable, Sendable {
        public let kind: Kind
        public let items: [Item]
    }

    public let version: String
    /// The day it came out, as the file has it: "2026-12-25".
    public let day: String
    /// The line that sums it up.
    public let summary: String
    public let sections: [Section]
    public var id: String { version }

    /// Reads a version's own text: a line that sums it up, then `### New` and the others with `- ` items. It stops at the
    /// next `## `, which in a GitHub release is how to install. A section it doesn't know is left out.
    public init(version: String, day: String = "", body: String) {
        var summary = "", sections: [Section] = [], kind: Kind?, items: [Item] = [], known = true
        func close() {
            if let kind, !items.isEmpty { sections.append(Section(kind: kind, items: items)) }
            items = []
        }
        for raw in body.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("## ") { break }
            if line.hasPrefix("### ") {
                close()
                kind = Kind(rawValue: String(line.dropFirst(4)))
                known = kind != nil
            } else if line.hasPrefix("- ") {
                if kind != nil { items.append(Item(line: String(line.dropFirst(2)))) }
            } else if kind == nil, known, summary.isEmpty {
                summary = line
            }
        }
        close()
        (self.version, self.day, self.summary, self.sections) = (version, day, summary, sections)
    }

    /// The new features, which get a tile each.
    public var features: [Item] { sections.first { $0.kind == .new }?.items ?? [] }
    /// The other sections, which are lists.
    public var lists: [Section] { sections.filter { $0.kind != .new } }

    /// "December 25, 2026" in `locale`, or nothing for a day it can't read.
    public func date(locale: Locale = L10n.dateLocale()) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return "" }
        let f = DateFormatter()
        (f.calendar, f.timeZone, f.locale, f.dateStyle) = (calendar, .gmt, locale, .long)
        return f.string(from: date)
    }
}

extension VersionNotes.Item {
    init(line: String) {
        var rest = line, symbol: String?, title: String?
        if let open = rest.range(of: "<!--"), let end = rest.range(of: "-->", range: open.upperBound..<rest.endIndex) {
            symbol = rest[open.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespaces)
            rest.removeSubrange(open.lowerBound..<end.upperBound)
        }
        if rest.hasPrefix("**"), let end = rest.dropFirst(2).range(of: "**") {
            var name = String(rest[..<end.lowerBound].dropFirst(2))
            if name.hasSuffix(".") { name.removeLast() }
            title = name
            rest = String(rest[end.upperBound...])
        }
        self.init(title: title, text: rest.trimmingCharacters(in: .whitespaces), symbol: symbol)
    }
}

/// Every version, newest first.
public struct VersionHistory: Equatable, Sendable {
    public let versions: [VersionNotes]

    /// Reads CHANGELOG.md. Its headings are `## 1.0.0 (2026-12-25)`; anything before the first is about the file.
    public init(_ text: String) {
        var found: [VersionNotes] = [], heading: (version: String, day: String)?, body: [Substring] = []
        func close() {
            if let heading { found.append(VersionNotes(version: heading.version, day: heading.day, body: body.joined(separator: "\n"))) }
            body = []
        }
        for line in text.split(whereSeparator: \.isNewline) {
            guard line.hasPrefix("## ") else { body.append(line); continue }
            close()
            let parts = line.dropFirst(3).split(separator: " ")
            heading = parts.first.map { (String($0), parts.count > 1 ? parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "()")) : "") }
        }
        close()
        versions = found
    }

    /// Whether `a` came before `b`: "1.9.0" before "1.10.0".
    public static func isOlder(_ a: String, than b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedAscending
    }

    /// What the version history window has open from the start: everything new to someone who last had `seen`, up to `current`;
    /// without a `seen` that is older, `current` alone, or the newest for a build that has no entry. The rest is in `earlier`.
    public func open(seen: String?, current: String) -> [VersionNotes] {
        if let seen, Self.isOlder(seen, than: current) {
            let new = versions.filter { Self.isOlder(seen, than: $0.version) && !Self.isOlder(current, than: $0.version) }
            if !new.isEmpty { return new }
        }
        return Array((versions.filter { $0.version == current } + versions.prefix(1)).prefix(1))
    }

    /// Whether the window opens by itself, once, after an update: only when it brought a new feature. A version that only
    /// mends things leaves it at the "Cra updated!" card, and a first launch has the welcome instead.
    /// `seen` is the version that ran before this one here, nil when none kept it.
    public func opensByItself(seen: String?, current: String, updated: Bool, onboarding: Bool) -> Bool {
        guard !onboarding, updated || seen.map({ Self.isOlder($0, than: current) }) == true else { return false }
        let new = open(seen: seen, current: current).filter { !Self.isOlder(current, than: $0.version) }
        return new.contains { $0.version == current } && new.contains { !$0.features.isEmpty }
    }
}
