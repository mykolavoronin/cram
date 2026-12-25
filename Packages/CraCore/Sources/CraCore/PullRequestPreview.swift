import Foundation

public struct PullRequestChecks: Codable, Equatable {
    public var passed: Int
    public var failed: Int
    public var pending: Int
    public var skipped: Int
    public var failing: [String]
    /// The most a count may be; GitHub's checks page lists far fewer jobs.
    public static let maxCount = 100_000

    public init(passed: Int = 0, failed: Int = 0, pending: Int = 0, skipped: Int = 0, failing: [String] = []) {
        self.passed = passed; self.failed = failed; self.pending = pending; self.skipped = skipped; self.failing = failing
    }

    private enum CodingKeys: String, CodingKey { case passed, failed, pending, skipped, failing }
    /// A plugin's answer: a count below zero or above `maxCount` is refused, so the card's sums can't overflow.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func count(_ key: CodingKeys) throws -> Int {
            let value = try c.decode(Int.self, forKey: key)
            guard (0...Self.maxCount).contains(value) else {
                throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "Check count out of range")
            }
            return value
        }
        passed = try count(.passed); failed = try count(.failed); pending = try count(.pending); skipped = try count(.skipped)
        failing = try c.decode([String].self, forKey: .failing)
    }
}

/// An empty or failed answer is finished too; only a new item version starts another request.
public struct PullRequestChecksCache {
    public struct Key: Hashable {
        public var url: String
        public var revision: String?
        public var updatedAt: Date?
        public init(_ item: LiveFolderPluginItem) {
            url = item.url; revision = item.revision; updatedAt = item.revision == nil ? item.updatedAt : nil
        }
    }
    private enum Entry { case fetching, finished(PullRequestChecks?) }
    private var entries: [Key: Entry] = [:]
    public init() {}
    public mutating func begin(_ key: Key) -> Bool {
        guard entries[key] == nil else { return false }
        entries[key] = .fetching
        return true
    }
    public mutating func finish(_ key: Key, checks: PullRequestChecks?) { entries[key] = .finished(checks) }
    public func reservesSlot(for key: Key) -> Bool {
        if case .finished(let checks) = entries[key] {
            guard let checks else { return false }
            return checks.passed + checks.failed + checks.pending + checks.skipped > 0
        }
        return true
    }
    public func checks(for key: Key) -> PullRequestChecks? {
        if case .finished(let checks) = entries[key] { return checks }
        return nil
    }
}

/// Where reviews stand, for a source whose lists don't say (GitHub). A review doesn't change the head commit but
/// does change the pull request's date, so each date is asked for once; the last answer shows until the next is in.
public struct PullRequestReviewCache {
    public typealias Review = LiveFolderPluginItem.Details.Review
    private struct Entry { var asked: Date?; var review: Review? }
    private var entries: [String: Entry] = [:]
    public init() {}
    /// Whether to ask: never when the item brought its own state.
    public mutating func begin(_ item: LiveFolderPluginItem) -> Bool {
        guard item.details?.review == nil else { return false }
        if let entry = entries[item.url], entry.asked == item.updatedAt { return false }
        entries[item.url] = Entry(asked: item.updatedAt, review: entries[item.url]?.review)
        return true
    }
    /// An answer for an older date than the last one asked for is dropped.
    public mutating func finish(_ item: LiveFolderPluginItem, review: Review?) {
        guard entries[item.url]?.asked == item.updatedAt else { return }
        entries[item.url]?.review = review
    }
    public func review(for item: LiveFolderPluginItem) -> Review? { item.details?.review ?? entries[item.url]?.review }
}

/// What the card asks a plug-in for when it shows, beside what the folder's refresh brought.
public struct PullRequestHover {
    /// The plug-in's optional methods, by their names.
    public enum Method: String, CaseIterable, Sendable { case checks, review }

    /// Either method's input.
    public struct Request: Encodable {
        public var url: String
        public var revision: String?
        /// Unix seconds, as in a snapshot.
        public var updatedAt: Double?
        public var settings: [String: String]
        public var state: [String: String]
        public init(_ item: LiveFolderPluginItem, _ configuration: LiveFolderPluginConfiguration) {
            url = item.url; revision = item.revision; updatedAt = item.updatedAt?.timeIntervalSince1970
            settings = configuration.settings; state = configuration.state
        }
    }

    private struct Answer: Decodable {
        var checks: PullRequestChecks?
        var review: LiveFolderPluginItem.Details.Review?
    }

    private var checksCache = PullRequestChecksCache()
    private var reviewCache = PullRequestReviewCache()
    public init() {}

    /// The methods to ask now; each answer goes to `finish`.
    public mutating func begin(_ item: LiveFolderPluginItem) -> [Method] {
        var methods: [Method] = []
        if checksCache.begin(.init(item)) { methods.append(.checks) }
        if reviewCache.begin(item) { methods.append(.review) }
        return methods
    }
    /// Nil or unreadable data (no such method, a failed request) is an answer with nothing in it. Returns whether it had any.
    @discardableResult
    public mutating func finish(_ method: Method, _ item: LiveFolderPluginItem, answer data: Data?) -> Bool {
        let answer = data.flatMap { try? JSONDecoder().decode(Answer.self, from: $0) }
        switch method {
        case .checks:
            checksCache.finish(.init(item), checks: answer?.checks)
            return answer?.checks != nil
        case .review:
            reviewCache.finish(item, review: answer?.review)
            return answer?.review != nil
        }
    }
    public func checks(for item: LiveFolderPluginItem) -> PullRequestChecks? { checksCache.checks(for: .init(item)) }
    public func reservesChecksSlot(for item: LiveFolderPluginItem) -> Bool { checksCache.reservesSlot(for: .init(item)) }
    public func review(for item: LiveFolderPluginItem) -> LiveFolderPluginItem.Details.Review? { reviewCache.review(for: item) }
}

public enum PullRequestPreview {
    public struct Label: Equatable {
        public var name: String
        public var color: RGB?
        public var textColor: RGB? { color.map { PullRequestPreview.labelTextColor($0) } }
    }
    public struct Checks: Equatable {
        public enum State { case passed, failed, pending }
        public var state: State
        public var passed: Int
        public var total: Int
    }
    public struct Review: Equatable {
        public enum Tone { case approved, changesRequested, waiting }
        public var tone: Tone
        public var title: String

        init(_ review: LiveFolderPluginItem.Details.Review) {
            switch review {
            case .approved: tone = .approved; title = L10n.tr("Approved")
            case .changesRequested: tone = .changesRequested; title = L10n.tr("Changes requested")
            case .required: tone = .waiting; title = L10n.tr("Review required")
            case .awaitingYou: tone = .waiting; title = L10n.tr("Awaiting your review")
            }
        }
    }
    public struct Card: Equatable {
        public var repo: String
        public var number: String
        public var title: String
        public var author: String?
        public var draft: Bool
        public var review: Review?
        public var age: String?
        public var checks: Checks?
        public var failing: [String]
        public var extraFailing: Int
        public var commentCount: Int?
        public var tasks: LiveFolderPluginItem.Details.Tasks?
        public var labels: [Label]
        public var extraLabels: Int
        public func showsStatusRow(reservingChecks: Bool) -> Bool {
            reservingChecks || draft || review != nil || checks != nil || commentCount != nil || tasks != nil
        }
    }

    /// "owner/repo #3" of a pull request page on GitHub or Bitbucket.
    public static func identity(for url: String) -> String? {
        guard let u = URLComponents(string: url), u.scheme == "https",
              let route = ["github.com": "pull", "bitbucket.org": "pull-requests"][u.host?.lowercased() ?? ""],
              u.user == nil, u.password == nil, u.port == nil else { return nil }
        let parts = u.path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count >= 5, !parts[1].isEmpty, !parts[2].isEmpty, parts[3] == route,
              !parts[4].isEmpty, parts[4].allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return "\(parts[1])/\(parts[2]) #\(parts[4])"
    }

    public static func card(item: LiveFolderPluginItem, checks: PullRequestChecks?,
                            review: LiveFolderPluginItem.Details.Review? = nil, now: Date) -> Card {
        let identity = identity(for: item.url)?.components(separatedBy: " #") ?? []
        let labels = item.details?.labels ?? []
        var card = Card(repo: identity.first ?? "", number: identity.last ?? "", title: item.title,
                        author: item.subtitle.flatMap { $0.isEmpty ? nil : $0 }, draft: item.details?.draft == true,
                        review: (item.details?.review ?? review).map(Review.init),
                        age: item.updatedAt.map { age(seconds: max(0, now.timeIntervalSince($0))) },
                        failing: [], extraFailing: 0,
                        commentCount: item.details?.commentCount.flatMap { $0 > 0 ? $0 : nil }, tasks: item.details?.tasks,
                        labels: labels.prefix(3).map { Label(name: $0.name, color: rgb($0.color)) },
                        extraLabels: max(0, labels.count - 3))
        if let checks {
            let done = checks.passed + checks.skipped
            let total = done + checks.failed + checks.pending
            if total > 0 {
                card.checks = Checks(state: checks.failed > 0 ? .failed : checks.pending > 0 ? .pending : .passed,
                                     passed: done, total: total)
            }
            if checks.failed > 0 {
                card.failing = Array(checks.failing.prefix(3))
                card.extraFailing = max(0, checks.failed - card.failing.count)
            }
        }
        return card
    }

    private static func rgb(_ hex: String?) -> RGB? {
        guard let hex else { return nil }
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.allSatisfy(\.isHexDigit), let color = HexColor.components(digits) else { return nil }
        return RGB(color.r, color.g, color.b)
    }

    private static func labelTextColor(_ color: RGB) -> RGB {
        func luminance(_ c: RGB) -> Double {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
        }
        let target = 4.5 * (luminance(RGB(25 / 255, 24 / 255, 23 / 255)) + 0.05) - 0.05
        guard luminance(color) < target else { return color }
        let (h, s, l) = SpaceTheme.hsl(color)
        let hue = SpaceTheme.rgb(h: h, s: 1, v: 1)
        func at(_ lightness: Double) -> RGB {
            let chroma = (1 - abs(2 * lightness - 1)) * s, m = lightness - chroma / 2
            return RGB(m + hue.0 * chroma, m + hue.1 * chroma, m + hue.2 * chroma)
        }
        var low = l, high = 1.0
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if luminance(at(middle)) < target { low = middle } else { high = middle }
        }
        return at(high)
    }

    private static func age(seconds: TimeInterval) -> String {
        if seconds < 60 { return L10n.tr("just now") }
        let units: [(TimeInterval, Calendar.Component)] = [(31536000, .year), (2592000, .month), (604800, .weekOfMonth),
                                                          (86400, .day), (3600, .hour), (60, .minute)]
        let (duration, unit) = units.first { seconds >= $0.0 }!
        let count = Int(seconds / duration)
        var ago = DateComponents()
        ago.setValue(-count, for: unit)
        // GitHub's "yesterday", but "1 week ago" rather than "last week".
        return L10n.ago(named: unit == .day && count == 1).localizedString(from: ago)
    }
}
