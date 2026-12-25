import Foundation

/// The history between Macs (history.json, what the command bar suggests from): the pages visited in the last `window`, and
/// what was deleted in that time. Sent encrypted only (SyncMacFile.encrypted). A page both Macs visited keeps the later
/// visit; one deleted on either goes from both, unless it was visited again since.
public enum HistorySync {
    /// How far back it reaches, as Chrome keeps its own history.
    public static let window: TimeInterval = 90 * 86_400
    /// The most pages one Mac sends, the ones visited last.
    public static let cap = 4000
    /// Every visit changes the history: a Mac sends its own this often, and a deletion at once.
    public static let sendInterval: TimeInterval = 600

    /// Browsing data cleared (BrowsingDataClear.Range): pages last visited between `from` and `to`, on every Mac.
    public struct Cleared: Codable, Hashable {
        public var from: Date?
        public var to: Date
        /// When it was cleared.
        public var at: Date

        public init(from: Date?, to: Date, at: Date) {
            self.from = from
            self.to = to
            self.at = at
        }

        func contains(_ date: Date) -> Bool { !(to < date) && (from.map { date.isAtOrAfter($0) } ?? true) }
    }

    /// What a person deleted here or on another Mac, never what a limit dropped. Kept in the data folder.
    public struct Deleted: Codable, Equatable {
        /// A page in one profile (or `everyProfile`) with when it was deleted, by a hash: no address is listed anywhere.
        public var pages: [String: Date]
        public var cleared: [Cleared]

        public init(pages: [String: Date] = [:], cleared: [Cleared] = []) {
            self.pages = pages
            self.cleared = cleared
        }

        static let everyProfile = "*"

        /// The pages of `urls` that left the history between `before` and `after`, or left it in some of their profiles.
        public mutating func note(_ urls: some Sequence<String>, before: [String: HistoryEntry], after: [String: HistoryEntry], now: Date,
                                  hash: (String) -> String) {
            for url in urls {
                guard let was = before[url] else { continue }
                if let left = after[url] {
                    for profile in was.profiles ?? [] where !(left.profiles ?? []).contains(profile) {
                        pages[hash(Self.name(url, profile))] = now
                    }
                } else {
                    pages[hash(Self.name(url, Self.everyProfile))] = now
                }
            }
        }

        public mutating func note(_ range: BrowsingDataClear.Range, now: Date) {
            switch range {
            case .allTime: cleared.append(Cleared(from: nil, to: now, at: now))
            case .since(let date): cleared.append(Cleared(from: date, to: now, at: now))
            case .before(let date): cleared.append(Cleared(from: nil, to: date, at: now))
            }
        }

        static func name(_ url: String, _ profile: String) -> String { "\(profile)\n\(url)" }

        func kept(now: Date) -> Deleted {
            let since = now.addingTimeInterval(-HistorySync.window)
            return Deleted(pages: pages.filter { $0.value.isAtOrAfter(since) }, cleared: cleared.filter { $0.at.isAtOrAfter(since) })
        }

        /// Both, the later deletion of a page.
        public mutating func add(_ other: Deleted) {
            pages.merge(other.pages) { max($0, $1) }
            cleared += Set(other.cleared).subtracting(cleared).sorted { ($0.at, $0.to) < ($1.at, $1.to) }
        }

        /// What `other` has deleted that isn't known here.
        func missing(from other: Deleted) -> Deleted {
            Deleted(pages: other.pages.filter { theirs in pages[theirs.key].map { $0 < theirs.value } ?? true },
                    cleared: other.cleared.filter { !cleared.contains($0) })
        }

        /// The entry without what was deleted of it; nil when nothing is left.
        func left(of entry: HistoryEntry, hash: (String) -> String) -> HistoryEntry? {
            if cleared.contains(where: { $0.contains(entry.lastVisit) }) { return nil }
            guard !pages.isEmpty else { return entry }
            func gone(_ profile: String) -> Bool { pages[hash(Self.name(entry.url, profile))].map { $0.isAtOrAfter(entry.lastVisit) } ?? false }
            if gone(Self.everyProfile) { return nil }
            guard let profiles = entry.profiles, !profiles.isEmpty else { return entry }
            var entry = entry
            entry.profiles = profiles.filter { !gone($0) }
            return entry.profiles == [] ? nil : entry
        }
    }

    public struct Payload: Codable, Equatable {
        public var entries: [HistoryEntry]
        public var deleted: Deleted

        public init(entries: [HistoryEntry], deleted: Deleted) {
            self.entries = entries
            self.deleted = deleted
        }

        /// The same history always gives the same bytes, so one that didn't change is never sent again.
        public func encoded() -> Data {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return (try? encoder.encode(self)) ?? Data()
        }
    }

    public static func payload(_ history: some Collection<HistoryEntry>, deleted: Deleted, now: Date) -> Payload {
        let since = now.addingTimeInterval(-window)
        let recent = history.filter { $0.lastVisit.isAtOrAfter(since) }
            .sorted { $0.lastVisit != $1.lastVisit ? $0.lastVisit > $1.lastVisit : $0.url < $1.url }
        var entries = Array(recent.prefix(cap))
        // Whole seconds, as history.json keeps them: a relaunch changes nothing.
        for i in entries.indices { entries[i].lastVisit = Date(timeIntervalSince1970: entries[i].lastVisit.timeIntervalSince1970.rounded(.down)) }
        return Payload(entries: entries, deleted: deleted.kept(now: now))
    }

    public struct Merged: Equatable {
        /// Entries that are new here or changed, as they are now.
        public var changed: [HistoryEntry] = []
        /// Those of `changed` this Mac didn't have.
        public var new: [HistoryEntry] = []
        /// Pages another Mac deleted, each with the profiles it left (nil: all it was in, which weren't known).
        public var removed: [HistoryEntry] = []
        public var deleted: Deleted
    }

    /// This Mac's history after the other Macs'. `full`: how many pages this Mac keeps at least once it trims; a page older
    /// than all of those isn't taken, as it would go at the next trim.
    public static func merge(_ history: [String: HistoryEntry], deleted known: Deleted, others: [Payload], full: Int, now: Date,
                             hash: (String) -> String) -> Merged {
        let since = now.addingTimeInterval(-window)
        let known = known.kept(now: now)
        var out = Merged(deleted: known)
        for other in others { out.deleted.add(other.deleted.kept(now: now)) }
        // Only what the other Macs deleted takes a page out here, and once: this Mac's own did already, and an import after
        // it may have brought older pages back.
        let fresh = known.missing(from: out.deleted)
        var here = history
        var changed: Set<String> = []
        if fresh != Deleted() {
            for (url, entry) in history {
                let left = fresh.left(of: entry, hash: hash)
                guard left != entry else { continue }
                here[url] = left
                var removed = entry
                if let left {
                    changed.insert(url)
                    removed.profiles = entry.profiles?.filter { !(left.profiles ?? []).contains($0) }
                }
                out.removed.append(removed)
            }
            out.removed.sort { $0.url < $1.url }
        }
        let oldest = here.count >= full ? here.values.map(\.lastVisit).min() : nil
        for theirs in others.flatMap(\.entries) where theirs.url.hasPrefix("http") && theirs.lastVisit.isAtOrAfter(since) {
            guard let theirs = out.deleted.left(of: theirs, hash: hash) else { continue }
            guard let ours = here[theirs.url] else {
                if let oldest, theirs.lastVisit < oldest { continue }
                here[theirs.url] = theirs
                changed.insert(theirs.url)
                continue
            }
            let both = joined(ours, theirs)
            guard both != ours else { continue }
            here[theirs.url] = both
            changed.insert(theirs.url)
        }
        out.changed = changed.sorted().compactMap { here[$0] }
        out.new = out.changed.filter { history[$0.url] == nil }
        return out
    }

    /// Counts take the higher, not the sum: the same file is read many times.
    static func joined(_ ours: HistoryEntry, _ theirs: HistoryEntry) -> HistoryEntry {
        var e = ours
        if ours.lastVisit < theirs.lastVisit {
            e.lastVisit = theirs.lastVisit
            if !theirs.title.isEmpty { e.title = theirs.title }
        }
        e.visitCount = max(ours.visitCount, theirs.visitCount)
        if let typed = theirs.typedCount { e.typedCount = max(ours.typedCount ?? 0, typed) }
        if let profiles = theirs.profiles {
            // Not known here means every profile suggests it, which stays so.
            if let known = ours.profiles { e.profiles = known + profiles.filter { !known.contains($0) } }
        }
        return e
    }
}
