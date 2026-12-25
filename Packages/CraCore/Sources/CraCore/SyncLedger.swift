import Foundation

/// Things by key, each with when it last changed and on which side it went: what two Macs exchange so that both end with
/// the same (Boosts, saved passwords). The later change of a key wins, a deletion too, whatever order the ledgers arrive in,
/// and merging one again changes nothing. A deletion is kept for good, so a Mac that was away for months doesn't bring the
/// thing back.
public struct SyncLedger<Value: Codable & Equatable>: Equatable {
    public struct Entry: Codable, Equatable {
        /// nil: deleted.
        public var value: Value?
        public var at: Date

        public init(value: Value?, at: Date) {
            self.value = value
            self.at = at
        }
    }

    public internal(set) var entries: [String: Entry]

    public init(entries: [String: Entry] = [:]) { self.entries = entries }

    /// The keys that aren't deleted.
    public var live: Set<String> { Set(entries.filter { $0.value.value != nil }.keys) }

    /// Notes what is on this Mac: a value that isn't the ledger's changed here, a key in `missing` was deleted here.
    /// `changedAt` is when, for a value that knows; else `now`. A change made here is always later than what it replaced,
    /// also with a clock that runs behind the other Mac's.
    public mutating func note(_ here: [String: Value], missing: Set<String> = [], now: Date, changedAt: (Value) -> Date? = { _ in nil }) {
        for (key, value) in here where entries[key]?.value != value {
            entries[key] = Entry(value: value, at: Self.later(changedAt(value) ?? now, than: entries[key]?.at))
        }
        for key in missing where entries[key]?.value != nil {
            entries[key] = Entry(value: nil, at: Self.later(now, than: entries[key]?.at))
        }
    }

    /// Takes the other Mac's later changes. The keys whose value changed here by it.
    @discardableResult
    public mutating func merge(_ other: SyncLedger) -> Set<String> {
        var changed: Set<String> = []
        for (key, theirs) in other.entries {
            guard let ours = entries[key] else {
                entries[key] = theirs
                if theirs.value != nil { changed.insert(key) }
                continue
            }
            guard theirs != ours, Self.wins(theirs, over: ours) else { continue }
            entries[key] = theirs
            if theirs.value != ours.value { changed.insert(key) }
        }
        return changed
    }

    static func later(_ date: Date, than old: Date?) -> Date {
        guard let old, date.isAtOrBefore(old) else { return date }
        return old.addingTimeInterval(0.001)
    }

    /// At the same moment, a value over a deletion, and of two values the same one on every Mac.
    private static func wins(_ a: Entry, over b: Entry) -> Bool {
        if a.at != b.at { return a.at > b.at }
        guard let x = a.value else { return false }
        guard let y = b.value else { return true }
        return bytes(y).lexicographicallyPrecedes(bytes(x))
    }

    private static func bytes(_ value: Value) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(value)) ?? Data()
    }

    /// The same ledger always gives the same bytes, so one that didn't change is never written again.
    public func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)) ?? Data()
    }
}

extension SyncLedger: Codable {
    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    /// Entry by entry, so one a newer Cra wrote in a way this one can't read is left out, not the whole ledger.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        entries = [:]
        for key in c.allKeys { entries[key.stringValue] = try? c.decode(Entry.self, forKey: key) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        for (key, entry) in entries { try c.encode(entry, forKey: Key(stringValue: key)) }
    }
}
