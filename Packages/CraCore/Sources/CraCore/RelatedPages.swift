import Foundation

/// Add Related Pages: which open tabs and visited pages are about the same thing as what a tab holds (after Dia's Add
/// context). It works on titles and addresses here on the Mac and only suggests: a page joins the tab, and so reaches the
/// chat's AI tool, once the person adds it.
public enum RelatedPages {
    public struct Page: Equatable, Sendable {
        public let title: String
        public let url: String
        /// The tab that shows it, nil for a page from history.
        public let tab: UUID?
        /// When it was last visited; nil for an open tab.
        public let visited: Date?

        public init(title: String, url: String, tab: UUID? = nil, visited: Date? = nil) {
            (self.title, self.url, self.tab, self.visited) = (title, url, tab, visited)
        }
    }

    public static let limit = 4
    /// History older than this is another errand.
    public static let reach: TimeInterval = 60 * 60 * 24 * 60

    /// The pages of `candidates` that share the telling words of `inside`, the closest first. A word that many candidates
    /// have says little, whatever the language.
    public static func suggest(for inside: [Page], among candidates: [Page], now: Date) -> [Page] {
        let wanted = inside.reduce(into: Set<String>()) { $0.formUnion(words($1)) }
        guard !wanted.isEmpty else { return [] }
        var seen = Set(inside.map { key($0.url) })
        // Open tabs first: a page both open and in history is offered as its tab.
        let pool = (candidates.filter { $0.tab != nil } + candidates.filter { $0.tab == nil })
            .filter { page in
                guard ["http", "https", "note"].contains(URL(string: page.url)?.scheme?.lowercased() ?? "") else { return false }
                if let visited = page.visited, now.timeIntervalSince(visited) > reach { return false }
                return seen.insert(key(page.url)).inserted
            }
            .map { (page: $0, words: words($0)) }
        var spread: [String: Int] = [:]
        for entry in pool { for word in entry.words where wanted.contains(word) { spread[word, default: 0] += 1 } }
        let common = max(4, pool.count / 5)
        let scored = pool.enumerated().compactMap { index, entry -> (score: Double, index: Int, page: Page)? in
            let shared = entry.words.filter { wanted.contains($0) && spread[$0, default: 0] <= common }
            guard !shared.isEmpty else { return nil }
            var score = shared.reduce(0) { $0 + 1 / Double(spread[$1, default: 1]).squareRoot() }
            // Half of a short title says more than one word of a long one.
            score += Double(shared.count) / Double(entry.words.count)
            if entry.page.tab != nil { score += 0.5 }
            if let visited = entry.page.visited { score += 0.3 * max(0, 1 - now.timeIntervalSince(visited) / reach) }
            return (score, index, entry.page)
        }
        return scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }.prefix(limit).map(\.page)
    }

    /// One address however it is written: no scheme's case, `www.`, last slash or fragment.
    static func key(_ url: String) -> String {
        guard var parts = URLComponents(string: url) else { return url }
        parts.fragment = nil
        let host = (parts.host ?? "").lowercased()
        let path = parts.path.hasSuffix("/") ? String(parts.path.dropLast()) : parts.path
        return "\(host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)\(path)?\(parts.query ?? "")"
    }

    /// A title's words that can tell what a page is about, without its site's name.
    static func words(_ page: Page) -> Set<String> {
        let site = Set((URL(string: page.url)?.host ?? "").lowercased().split(separator: ".").map(String.init))
        return Set(page.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
            .filter { $0.count > 3 && !site.contains($0) && !plain.contains($0) && $0.contains(where: \.isLetter) })
    }

    private static let plain: Set<String> = [
        "about", "after", "best", "from", "have", "home", "homepage", "into", "just", "more", "most", "official", "online", "over", "page",
        "search", "site", "that", "their", "them", "then", "there", "these", "this", "untitled", "website", "welcome", "what", "when", "where",
        "which", "with", "your", "note", "chat",
    ]
}
