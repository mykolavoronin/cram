import Foundation

/// What macOS's Spotlight finds of Cra's: every normal space, and the tabs in its favorites, pinned and Today lists.
/// The index is macOS's own, on this Mac; System Settings ▸ Spotlight turns an app's results off. Incognito and Blank
/// Windows never get here (`SpotlightIndexer` reads `orderedSpaces` without them), and a page only Cra can open
/// (chrome://, cra://, data:) isn't listed.
public struct SpotlightEntry: Equatable, Sendable {
    /// What an entry opens. Its text is the entry's identifier in the index, which macOS hands back when it is picked.
    public enum Target: Hashable, Sendable {
        case tab(UUID)
        case space(UUID)

        public var identifier: String {
            switch self {
            case .tab(let id): return "tab." + id.uuidString
            case .space(let id): return "space." + id.uuidString
            }
        }

        public init?(identifier: String) {
            let parts = identifier.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, let id = UUID(uuidString: String(parts[1])) else { return nil }
            switch parts[0] {
            case "tab": self = .tab(id)
            case "space": self = .space(id)
            default: return nil
            }
        }
    }

    public let target: Target
    public let title: String
    /// The line under the title: a tab's site and space.
    public let detail: String
    /// A tab's address; nil for a space.
    public let url: URL?

    public static func space(_ id: UUID, title: String) -> SpotlightEntry? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        return SpotlightEntry(target: .space(id), title: title, detail: L10n.tr("Space"), url: nil)
    }

    public static func tab(_ id: UUID, title: String, address: String, space: String) -> SpotlightEntry? {
        // The pages Handoff can offer are the ones worth finding from outside Cra.
        guard let url = HandoffPage.url(for: address, offTheRecord: false) else { return nil }
        let host = url.host ?? ""
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let space = space.trimmingCharacters(in: .whitespacesAndNewlines)
        return SpotlightEntry(target: .tab(id), title: HandoffPage.title(title, of: url),
                              detail: space.isEmpty ? site : "\(site) · \(space)", url: url)
    }

    /// The first entry for each target: a favorite that several spaces share is one tab.
    public static func unique(_ entries: [SpotlightEntry]) -> [SpotlightEntry] {
        var seen = Set<Target>()
        return entries.filter { seen.insert($0.target).inserted }
    }

    /// What to tell the index after a change, so a page's new title rewrites one entry and not every tab.
    public static func changes(from old: [SpotlightEntry], to new: [SpotlightEntry]) -> (add: [SpotlightEntry], remove: [Target]) {
        let before = Dictionary(old.map { ($0.target, $0) }, uniquingKeysWith: { first, _ in first })
        let kept = Set(new.map(\.target))
        return (new.filter { before[$0.target] != $0 }, old.map(\.target).filter { !kept.contains($0) })
    }
}
