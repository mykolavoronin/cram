import Foundation

/// The Boosts between Macs: the user's own whole, and of Cra's own (BuiltInBoosts) only the switch, as each Mac makes those
/// itself. The later edit of a Boost wins.
public enum BoostSync {
    public struct Item: Codable, Equatable, Sendable {
        /// One of the user's own.
        public var boost: Boost?
        /// One of Cra's own: whether it is off.
        public var off: Bool?

        public init(boost: Boost? = nil, off: Bool? = nil) {
            self.boost = boost
            self.off = off
        }
    }

    public typealias Ledger = SyncLedger<Item>

    /// More of them than this gone at once, with none left, is a boosts.json that couldn't be read, not a person deleting
    /// Boosts one by one: they come back rather than go from the other Mac too.
    static let mostGoneAtOnce = 2

    /// This Mac's Boosts and ledger after a look at the other Macs' ledgers. `unfinished`: the Boost New Boost just made,
    /// which goes again if nothing is set in it, and so isn't sent yet.
    public static func sync(_ boosts: [Boost], unfinished: UUID? = nil, ledger old: Ledger, others: [Ledger], now: Date) -> (boosts: [Boost], ledger: Ledger) {
        var ledger = old
        var here: [String: Item] = [:]
        for boost in boosts where boost.id != unfinished {
            let key = boost.id.uuidString
            if !BuiltInBoosts.isBuiltIn(boost.id) {
                here[key] = Item(boost: boost)
            } else if !boost.enabled || ledger.entries[key] != nil {
                // On as it came says nothing: another Mac's off, older than this Mac's first look, still counts.
                here[key] = Item(off: !boost.enabled)
            }
        }
        // One of Cra's own that this Cra doesn't have wasn't deleted.
        var missing = Set(ledger.entries.filter { $0.value.value?.boost != nil }.keys).subtracting(here.keys)
        if missing.count > mostGoneAtOnce, !boosts.contains(where: { !BuiltInBoosts.isBuiltIn($0.id) }) { missing = [] }
        ledger.note(here, missing: missing, now: now)
        for other in others { ledger.merge(other) }
        oneOnPerSite(&ledger)
        return (applying(ledger, to: boosts), ledger)
    }

    /// One Boost a site is on at a time (#1857): two Macs that each turned one on keep the later, the same on both.
    static func oneOnPerSite(_ ledger: inout Ledger) {
        var on: [String: [String]] = [:]
        for (key, entry) in ledger.entries {
            if let boost = entry.value?.boost, boost.enabled { on[Boost.siteHost(boost.host), default: []].append(key) }
        }
        for keys in on.values where keys.count > 1 {
            let order = keys.sorted { a, b in
                let x = ledger.entries[a]!.at, y = ledger.entries[b]!.at
                return x != y ? x > y : a < b
            }
            for key in order.dropFirst() {
                // A moment after the change it follows from, not now: every Mac writes the same.
                ledger.entries[key]!.value!.boost!.enabled = false
                ledger.entries[key]!.at.addTimeInterval(0.001)
            }
        }
    }

    /// `boosts` as the ledger has them, in their order; the ones only other Macs had come after the user's own.
    static func applying(_ ledger: Ledger, to boosts: [Boost]) -> [Boost] {
        var known: Set<String> = []
        var own: [Boost] = [], builtIn: [Boost] = []
        for var boost in boosts {
            let key = boost.id.uuidString
            known.insert(key)
            guard !BuiltInBoosts.isBuiltIn(boost.id) else {
                if let off = ledger.entries[key]?.value?.off { boost.enabled = !off }
                builtIn.append(boost)
                continue
            }
            guard let entry = ledger.entries[key] else { own.append(boost); continue }
            if let theirs = entry.value?.boost, theirs.id == boost.id { own.append(theirs) }
        }
        let new = ledger.entries.filter { !known.contains($0.key) }.sorted { ($0.value.at, $0.key) < ($1.value.at, $1.key) }
            .compactMap { key, entry in entry.value?.boost.flatMap { $0.id.uuidString == key && !BuiltInBoosts.isBuiltIn($0.id) ? $0 : nil } }
        return own + new + builtIn
    }
}
