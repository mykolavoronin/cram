import Foundation

/// The passwords Cra saved, between Macs. Sent encrypted only (SyncMacFile.encrypted). They stay in Chromium's own store,
/// which a running Chromium keeps to itself: Cra reads a copy of it, and what other Macs changed waits (`Change`) for the
/// next launch, before Chromium opens it.
public enum LoginSync {
    /// A saved password. Times are Chromium's: microseconds since 1601.
    public struct Login: Codable, Equatable, Sendable {
        /// The profile's Chromium folder, the same on every Mac (BrowserProfile.directoryName).
        public var profile: String
        public var originURL: String
        public var actionURL: String
        public var usernameElement: String
        public var username: String
        public var passwordElement: String
        public var password: String
        public var signonRealm: String
        public var scheme: Int64
        public var created: Int64
        public var modified: Int64

        public init(profile: String, originURL: String, actionURL: String = "", usernameElement: String = "", username: String,
                    passwordElement: String = "", password: String, signonRealm: String, scheme: Int64 = 0, created: Int64, modified: Int64) {
            self.profile = profile
            self.originURL = originURL
            self.actionURL = actionURL
            self.usernameElement = usernameElement
            self.username = username
            self.passwordElement = passwordElement
            self.password = password
            self.signonRealm = signonRealm
            self.scheme = scheme
            self.created = created
            self.modified = modified
        }

        public var key: String { LoginSync.key(profile: profile, realm: signonRealm, username: username) }
    }

    /// One password a site and user name, as the import keeps them.
    public static func key(profile: String, realm: String, username: String) -> String { [profile, realm, username].joined(separator: "\n") }

    /// A profile's folder as Cra names one; a ledger can't name any other place on this Mac.
    public static func isProfileFolder(_ name: String) -> Bool {
        name == "Default" || (name.hasPrefix("Profile ") && UUID(uuidString: String(name.dropFirst(8)))?.uuidString == String(name.dropFirst(8)))
    }

    public typealias Ledger = SyncLedger<Login>

    /// What this Mac keeps between looks, encrypted as the file it sends is.
    public struct State: Codable, Equatable {
        public var ledger = Ledger()
        /// Passwords that went from this Mac all at once (`mostGoneAtOnce`): the other Macs keep them.
        public var absent: Set<String> = []
        public init() {}
    }

    /// A profile's store, read whole. One that couldn't be read says nothing about what was deleted, and isn't passed.
    public struct Store: Equatable {
        public var logins: [Login]
        /// Keys of rows whose password couldn't be decrypted: there, not deleted.
        public var unreadable: Set<String>
        public init(logins: [Login], unreadable: Set<String> = []) {
            self.logins = logins
            self.unreadable = unreadable
        }
    }

    /// What the next launch writes into the store.
    public struct Change: Codable, Equatable, Sendable {
        public var key: String
        public var profile: String
        public var realm: String
        public var username: String
        /// nil: delete it.
        public var login: Login?
        /// Chromium's time of the change: a password changed here after it stays.
        public var at: Int64

        public init(key: String, profile: String, realm: String, username: String, login: Login?, at: Int64) {
            self.key = key
            self.profile = profile
            self.realm = realm
            self.username = username
            self.login = login
            self.at = at
        }
    }

    /// More of a profile's passwords than this gone at once, with none left, is a store Chromium made anew (a damaged file)
    /// or a cleared profile: never a reason to delete them on every other Mac.
    static let mostGoneAtOnce = 2

    public static func date(_ chromium: Int64) -> Date { Date(timeIntervalSince1970: Double(chromium) / 1_000_000 - 11_644_473_600) }
    public static func chromiumTime(_ date: Date) -> Int64 { Int64(((date.timeIntervalSince1970 + 11_644_473_600) * 1_000_000).rounded()) }

    /// This Mac's state after a look at its stores and at the other Macs' ledgers, and the changes that wait for the next
    /// launch: `waiting`, what waited before, less what is out of date, and what came now.
    public static func sync(_ old: State, stores: [String: Store], waiting: [Change], others: [Ledger], now: Date) -> (state: State, waiting: [Change]) {
        var state = old
        var waits = Dictionary(waiting.map { ($0.key, $0) }) { _, last in last }
        var here: [String: Login] = [:]
        for (profile, store) in stores where isProfileFolder(profile) {
            var found: [String: Login] = [:]
            for login in store.logins where login.profile == profile {
                if let other = found[login.key], other.modified >= login.modified { continue }
                found[login.key] = login
            }
            here.merge(found) { a, _ in a }
            state.absent.subtract(found.keys)
            var changed: [String: Login] = [:]
            for (key, login) in found {
                let known = state.ledger.entries[key]
                // Only the password counts: the other Mac's page fields and times aren't a change here.
                if known?.value?.password == login.password { waits[key] = nil; continue }
                if let wait = waits[key] {
                    // Still the one from before the change that waits, unless it was changed here since.
                    guard login.modified > wait.at else { continue }
                    waits[key] = nil
                }
                changed[key] = login
            }
            var missing = Set(state.ledger.entries.filter { $0.value.value?.profile == profile }.keys)
                .subtracting(found.keys).subtracting(store.unreadable).subtracting(waits.keys).subtracting(state.absent)
            if missing.count > mostGoneAtOnce, found.isEmpty, store.unreadable.isEmpty {
                state.absent.formUnion(missing)
                missing = []
            }
            state.ledger.note(changed, missing: missing, now: now) { date($0.modified) }
        }
        for other in others {
            // The key is the login's own, and the profile a profile's folder.
            let sound = other.entries.filter { key, entry in
                let parts = key.split(separator: "\n", omittingEmptySubsequences: false)
                return parts.count == 3 && isProfileFolder(String(parts[0])) && (entry.value.map { $0.key == key } ?? true)
            }
            for key in state.ledger.merge(Ledger(entries: sound)) {
                guard let entry = state.ledger.entries[key] else { continue }
                state.absent.remove(key)
                let parts = key.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
                let change = Change(key: key, profile: parts[0], realm: parts[1], username: parts[2], login: entry.value, at: chromiumTime(entry.at))
                // Nothing to do when the store already is that way, if it was read.
                let done = stores[parts[0]] != nil && here[key]?.password == entry.value?.password
                waits[key] = done ? nil : change
            }
        }
        return (state, waits.values.sorted { $0.key < $1.key })
    }
}
