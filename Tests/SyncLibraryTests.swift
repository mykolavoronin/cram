import Foundation
import SQLite3

/// What syncs between Macs besides the bundle (SyncLibrary): Boosts and the Archive as they are, history and saved passwords
/// encrypted with a sync code. Two Macs on one folder, each with a data folder and Chromium password stores of its own
/// (scripts/test-cloud-sync.sh). The rules are CraCore's MacSyncTests.
@main
@MainActor
enum SyncLibraryTests {
    private static var checks = 0
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)

    static func main() {
        let data = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-library-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: data) }
        setenv("CRA_DATA_DIR", data.path, 1)
        aSealedFileOpensOnlyWithItsCodeAndName()
        boostsReachTheOtherMac(data)
        theArchiveReachesTheOtherMacThroughAFolder(data)
        theSecondMacAsksForTheFirstsCode(data)
        historyReachesTheOtherMacEncrypted(data)
        passwordsReachTheOtherMacAtItsNextLaunch(data)
        turningItOffTakesTheEncryptedFilesAway(data)
        aBusyOrMissingPasswordStoreDeletesNothing(data)
        whatWaitsGoesToAProfileThisMacHas(data)
        aCodeMovesToTheKeychainWithThePasswords(data)
        print("Sync between Macs: \(checks) checks passed")
    }

    private static func expect(_ ok: Bool, _ what: String, line: Int = #line) {
        guard ok else {
            FileHandle.standardError.write(Data("FAIL line \(line): \(what)\n".utf8))
            exit(1)
        }
        checks += 1
    }

    /// One Mac. Looks run at once on a test's clock.
    @MainActor
    private final class Mac {
        let name: String
        let clock = ManualScheduler(now: SyncLibraryTests.start)
        let store: SidebarStore
        let home: URL, chromium: URL
        var library: SyncLibrary
        let folder: URL
        var boosts: [Boost] = []
        var deletedPages: [String] = []
        var writes = 0
        let key: Data

        init(_ name: String, folder: URL, data: URL, key: String = "key") {
            self.name = name
            self.folder = folder
            for file in ["sidebar.json", "archive.json", "history.json", "commandbar.json"] { try? FileManager.default.removeItem(at: AppPaths.file(file)) }
            store = SidebarStore(clock: clock)
            home = data.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
            chromium = home.appendingPathComponent("Chromium", isDirectory: true)
            self.key = ChromiumCrypto.key(fromSecret: name + key)
            library = Self.make(name, store: store, clock: clock, home: home, chromium: chromium, keys: [self.key])
            wire()
        }

        private static func make(_ name: String, store: SidebarStore, clock: ManualScheduler, home: URL, chromium: URL, keys: [Data]) -> SyncLibrary {
            SyncLibrary(store: store, clock: clock, device: name.lowercased(), home: home.appendingPathComponent("MacSync", isDirectory: true),
                        chromium: chromium, pending: SyncLocalFile(url: home.appendingPathComponent("waiting.box")), localKeys: { keys })
        }

        private func wire() {
            library.boosts = { [unowned self] in (boosts, nil) }
            library.takeBoosts = { [unowned self] in boosts = $0 }
            library.deletePage = { [unowned self] url, _ in deletedPages.append(url); return true }
            library.wrote = { [unowned self] in writes += 1 }
            library.askForLook = { [unowned self] in library.look(in: folder, archive: true) }
        }

        /// Cra quits and opens again: what waited goes into the password store before Chromium starts.
        func relaunch(keys: [Data]? = nil) {
            let keys = keys ?? [key]
            SyncedLogins.applyPending(root: chromium, file: waiting, keys: { keys })
            library = Self.make(name, store: store, clock: clock, home: home, chromium: chromium, keys: keys)
            wire()
        }

        var waiting: SyncLocalFile { SyncLocalFile(url: home.appendingPathComponent("waiting.box")) }

        func look(after seconds: TimeInterval = 30, archive: Bool = true) {
            clock.advance(by: seconds)
            library.look(in: folder, archive: archive)
        }

        func file(_ kind: SyncMacFile) -> Data? { try? Data(contentsOf: folder.appendingPathComponent(kind.name(device: name.lowercased()))) }

        // Chromium's password store.

        private var loginData: URL { SyncedLogins.file(profile: "Default", root: chromium) }

        func sql(_ sql: String) {
            try? FileManager.default.createDirectory(at: loginData.deletingLastPathComponent(), withIntermediateDirectories: true)
            var db: OpaquePointer?
            sqlite3_open(loginData.path, &db)
            defer { sqlite3_close(db) }
            SyncLibraryTests.expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, "SQL: \(String(cString: sqlite3_errmsg(db)))")
        }

        func makePasswordStore() {
            sql("""
                CREATE TABLE logins (id INTEGER PRIMARY KEY AUTOINCREMENT, origin_url VARCHAR NOT NULL, action_url VARCHAR, username_element VARCHAR,
                    username_value VARCHAR, password_element VARCHAR, password_value BLOB, submit_element VARCHAR, signon_realm VARCHAR NOT NULL,
                    date_created INTEGER NOT NULL, blacklisted_by_user INTEGER NOT NULL, scheme INTEGER NOT NULL, password_type INTEGER,
                    times_used INTEGER, date_last_used INTEGER NOT NULL DEFAULT 0, date_password_modified INTEGER NOT NULL DEFAULT 0,
                    UNIQUE (origin_url, username_element, username_value, password_element, signon_realm));
                CREATE TABLE password_notes (id INTEGER PRIMARY KEY AUTOINCREMENT, parent_id INTEGER NOT NULL REFERENCES logins ON UPDATE CASCADE ON DELETE CASCADE
                    DEFERRABLE INITIALLY DEFERRED, value BLOB);
                """)
        }

        func save(_ user: String, _ password: String, site: String = "a.example") {
            let blob = ChromiumCrypto.encrypt(Data(password.utf8), key: key).map { String(format: "%02x", $0) }.joined()
            let at = LoginSync.chromiumTime(clock.now)
            sql("""
                DELETE FROM logins WHERE username_value = '\(user)' AND signon_realm = 'https://\(site)/';
                INSERT INTO logins (origin_url, action_url, username_element, username_value, password_element, password_value, submit_element, signon_realm,
                    date_created, blacklisted_by_user, scheme, date_password_modified)
                    VALUES ('https://\(site)/login', '', 'u', '\(user)', 'p', X'\(blob)', '', 'https://\(site)/', \(at), 0, 0, \(at));
                """)
        }

        var passwords: [String: String] {
            let store = SyncedLogins.read(profile: "Default", root: chromium, key: key, known: [], again: 0)
            return Dictionary((store?.logins ?? []).map { ($0.username, $0.password) }) { a, _ in a }
        }
    }

    private static func macs(_ data: URL, _ what: String) -> (Mac, Mac) {
        let folder = data.appendingPathComponent("folder-\(what)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return (Mac("Studio", folder: folder, data: data), Mac("Air", folder: folder, data: data))
    }

    /// Both look in turn until nothing is left to exchange.
    private static func settle(_ a: Mac, _ b: Mac, after seconds: TimeInterval = 30) {
        for _ in 0..<3 { a.look(after: seconds); b.look(after: seconds) }
    }

    /// The code from the first Mac, entered on the second.
    private static func share(_ a: Mac, _ b: Mac) {
        a.look()
        a.library.turnOn()
        b.look()
        var entered: SyncLibrary.Entered?
        b.library.enter(a.library.code ?? "") { entered = $0 }
        expect(entered == .taken && b.library.codeState == .on, "the first Mac's code is taken on the second")
    }

    private static func aSealedFileOpensOnlyWithItsCodeAndName() {
        let vault = SyncVault(), plain = Data("hunter2 hunter2 hunter2".utf8)
        let name = SyncMacFile.passwords.name(device: "a")
        guard let sealed = vault.seal(plain, name: name), let typed = SyncVault(code: vault.code.lowercased()) else { return expect(false, "sealed") }
        expect(typed == vault && typed.open(sealed, name: name) == plain, "the code typed on another Mac opens it")
        expect(!sealed.base64EncodedString().contains(plain.base64EncodedString()) && !String(decoding: sealed, as: UTF8.self).contains(vault.code), "and it holds neither the text nor the code")
        expect(SyncVault().open(sealed, name: name) == nil, "another code doesn't")
        expect(vault.open(sealed, name: SyncMacFile.passwords.name(device: "b")) == nil && vault.open(sealed, name: SyncMacFile.history.name(device: "a")) == nil,
               "nor does this one under another Mac's or kind's name")
        expect(vault.seal(plain, name: name) != sealed, "the same text is sealed anew each time")
        expect(SyncVault.id(of: sealed) == vault.id && vault.id != SyncVault().id, "a file says whose code it has")
        var text = String(decoding: sealed, as: UTF8.self)
        let at = text.index(text.startIndex, offsetBy: 40)
        text.replaceSubrange(at...at, with: text[at] == "A" ? "B" : "A")
        expect(vault.open(Data(text.utf8), name: name) == nil, "a changed file doesn't open")
    }

    private static func boostsReachTheOtherMac(_ data: URL) {
        let (a, b) = macs(data, "boosts")
        var one = Boost(host: "a.example", name: "One")
        a.boosts = [one]
        b.boosts = [Boost(host: "b.example", name: "Two")]
        settle(a, b)
        expect(Set(a.boosts.map(\.name)) == ["One", "Two"] && Set(b.boosts.map(\.name)) == ["One", "Two"], "each Mac has the other's Boosts")
        let writes = (a.writes, b.writes)
        settle(a, b)
        expect(writes == (a.writes, b.writes), "nothing is written while nothing changes")
        one.css = "p { color: red }"
        b.boosts = b.boosts.map { $0.id == one.id ? one : $0 }
        settle(a, b)
        expect(a.boosts.first { $0.id == one.id }?.css == one.css, "an edit reaches the other Mac")
        a.boosts.removeAll { $0.id == one.id }
        settle(a, b)
        b.relaunch()
        settle(a, b)
        expect(a.boosts.map(\.name) == ["Two"] && b.boosts.map(\.name) == ["Two"], "a deletion too, and it stays after a relaunch")
        expect(a.file(.passwords) == nil && a.file(.history) == nil, "with no code, neither passwords nor history leave a Mac")
        // A half-written file, or one that isn't Cra's: what was known of the Mac stays.
        try? Data("{".utf8).write(to: a.folder.appendingPathComponent(SyncMacFile.boosts.name(device: "air")))
        a.look()
        expect(a.boosts.map(\.name) == ["Two"], "a file that can't be read deletes nothing")
    }

    private static func theArchiveReachesTheOtherMacThroughAFolder(_ data: URL) {
        let (a, b) = macs(data, "archive")
        let tab = a.store.createTab(url: "https://example.com/archived", title: "Archived", select: false).id
        a.store.archiveTabs([tab], reason: .manual)
        a.look(archive: false)
        expect(a.file(.archive) == nil, "where CloudKit carries the Archive no file does")
        settle(a, b)
        expect(b.store.archive.contains { $0.id == tab }, "a tab archived on one Mac is in the other's Archive, through a folder")
        _ = b.store.restoreArchived(tab, select: false)
        settle(a, b)
        expect(!a.store.archive.contains { $0.id == tab }, "restored there, it leaves the first's")
    }

    private static func theSecondMacAsksForTheFirstsCode(_ data: URL) {
        let (a, b) = macs(data, "code")
        a.look()
        a.library.turnOn()
        expect(a.library.codeState == .on && a.library.code?.count == 34 && a.file(.history) != nil, "the first Mac makes a code, and its files go up")
        b.look()
        expect(b.library.codeState == .asks && b.library.code == nil, "the second sees them, and asks for the code")
        b.library.turnOn()
        expect(b.library.codeState == .asks, "turning it on there makes no second code")
        var entered: [SyncLibrary.Entered] = []
        b.library.enter("not a code") { entered.append($0) }
        b.library.enter(SyncVault().code) { entered.append($0) }
        expect(entered == [.notACode, .notTheOtherMacs] && b.library.codeState == .asks, "a slip and another code are turned down")
        b.library.enter(a.library.code ?? "") { entered.append($0) }
        expect(entered.last == .taken && b.library.codeState == .on, "the first Mac's is taken")
        b.relaunch()
        b.look()
        expect(b.library.codeState == .on && b.library.code == a.library.code, "and kept")
        for file in (try? FileManager.default.subpathsOfDirectory(atPath: b.home.path)) ?? [] {
            let bytes = (try? Data(contentsOf: b.home.appendingPathComponent(file))) ?? Data()
            expect(bytes.range(of: Data((a.library.code ?? "?").utf8)) == nil, "never as text on the disk (\(file))")
        }
        // Both made one before they saw each other.
        let (c, d) = macs(data, "codes")
        c.library.turnOn()
        d.library.turnOn()
        c.look(); d.look(); c.look()
        expect(c.library.codeState == .differs && d.library.codeState == .differs, "two codes are said on both")
        d.library.enter(c.library.code ?? "") { entered.append($0) }
        c.look()
        expect(entered.last == .taken && c.library.codeState == .on && d.library.codeState == .on, "until one takes the other's")
    }

    private static func historyReachesTheOtherMacEncrypted(_ data: URL) {
        let (a, b) = macs(data, "history")
        a.store.recordVisit(url: "https://a.example/secret-page", title: "A", profile: nil)
        b.store.recordVisit(url: "https://b.example/", title: "B", profile: nil)
        share(a, b)
        settle(a, b)
        expect(a.store.history["https://b.example/"]?.title == "B" && b.store.history["https://a.example/secret-page"]?.title == "A", "each has the other's pages")
        for name in (try? FileManager.default.contentsOfDirectory(atPath: a.folder.path)) ?? [] {
            let bytes = (try? Data(contentsOf: a.folder.appendingPathComponent(name))) ?? Data()
            expect(bytes.range(of: Data("a.example".utf8)) == nil, "the folder names no page (\(name))")
        }
        let sent = a.file(.history)
        a.store.recordVisit(url: "https://a.example/next", title: "Next", profile: nil)
        a.look()
        expect(a.file(.history) == sent, "a visit waits, so the file isn't written at every page")
        a.look(after: HistorySync.sendInterval)
        b.look()
        expect(b.store.history["https://a.example/next"] != nil, "and goes up within \(Int(HistorySync.sendInterval)) s")
        // Deleted on one, gone from both, also in Chromium's own history there.
        b.store.deleteHistoryPage("https://a.example/secret-page", profile: nil)
        b.clock.advance(by: 2)
        a.look()
        expect(a.store.history["https://a.example/secret-page"] == nil && a.deletedPages == ["https://a.example/secret-page"], "a deletion goes at once")
        a.relaunch()
        settle(a, b, after: HistorySync.sendInterval)
        expect(a.store.history["https://a.example/secret-page"] == nil && b.store.history["https://a.example/secret-page"] == nil, "and nothing brings it back")
        a.store.clearHistory(.allTime)
        a.clock.advance(by: 2)
        b.look()
        expect(b.store.history.isEmpty, "browsing data cleared on one is cleared on both")
    }

    private static func passwordsReachTheOtherMacAtItsNextLaunch(_ data: URL) {
        let (a, b) = macs(data, "passwords")
        a.makePasswordStore(); b.makePasswordStore()
        a.save("ann", "it's one"); b.save("bob", "two")
        share(a, b)
        settle(a, b)
        expect(b.passwords == ["bob": "two"], "Chromium's store isn't touched while it runs")
        b.relaunch(); a.relaunch()
        expect(a.passwords == ["ann": "it's one", "bob": "two"] && b.passwords == a.passwords, "at the next launch both have both")
        settle(a, b)
        expect((try? Data(contentsOf: a.waiting.url)) == nil, "nothing waits after")
        for (mac, name) in [(a, "waiting"), (b, "waiting")] {
            for file in (try? FileManager.default.subpathsOfDirectory(atPath: mac.home.path)) ?? [] {
                let bytes = (try? Data(contentsOf: mac.home.appendingPathComponent(file))) ?? Data()
                expect(bytes.range(of: Data("it's one".utf8)) == nil, "a password is nowhere as text (\(name), \(file))")
            }
        }
        // Changed on one, deleted on the other.
        a.clock.advance(by: 3600); b.clock.advance(by: 3600)
        a.save("ann", "new")
        b.sql("DELETE FROM logins WHERE username_value = 'bob'")
        settle(a, b)
        a.relaunch(); b.relaunch()
        expect(a.passwords == ["ann": "new"] && b.passwords == ["ann": "new"], "a change and a deletion reach the other Mac")
        settle(a, b)
        a.relaunch(); b.relaunch()
        expect(a.passwords == ["ann": "new"] && b.passwords == ["ann": "new"], "and stay")
    }

    private static func turningItOffTakesTheEncryptedFilesAway(_ data: URL) {
        let (a, b) = macs(data, "off")
        a.makePasswordStore(); b.makePasswordStore()
        a.save("ann", "one")
        share(a, b)
        settle(a, b)
        expect(b.waiting.read(keys: [b.key]) != .none, "a password waits on the second Mac")
        a.library.turnOff()
        expect(a.file(.passwords) == nil && a.file(.history) == nil && a.library.codeState == .off && a.library.code == nil, "its files go, and its code")
        a.look()
        expect(a.file(.passwords) == nil && a.library.codeState == .asks, "and don't come back")
        b.library.turnOff()
        b.relaunch()
        expect(b.passwords.isEmpty && a.passwords == ["ann": "one"], "what waited is dropped, and no Mac's own password is deleted")
    }

    private static func aBusyOrMissingPasswordStoreDeletesNothing(_ data: URL) {
        let (a, b) = macs(data, "missing")
        a.makePasswordStore(); b.makePasswordStore()
        for n in 0..<4 { a.save("user\(n)", "p\(n)") }
        share(a, b)
        settle(a, b)
        b.relaunch()
        settle(a, b)
        expect(b.passwords.count == 4, "four passwords on both")
        try? FileManager.default.removeItem(at: a.chromium)
        settle(a, b)
        a.makePasswordStore()
        settle(a, b)
        b.relaunch()
        expect(b.passwords.count == 4, "a store gone or made anew on one Mac deletes nothing on the other")
    }

    /// A profile Chromium hasn't opened here yet gets its store; one this Mac doesn't have gets none, and its passwords wait.
    private static func whatWaitsGoesToAProfileThisMacHas(_ data: URL) {
        let (a, _) = macs(data, "profiles")
        a.makePasswordStore()
        a.sql("CREATE TABLE meta (key LONGVARCHAR NOT NULL UNIQUE PRIMARY KEY, value LONGVARCHAR); INSERT INTO meta VALUES ('version', '43')")
        let here = "Profile \(UUID().uuidString)", gone = "Profile \(UUID().uuidString)"
        let changes = [here, gone].map { profile in
            let login = LoginSync.Login(profile: profile, originURL: "https://a.example/", username: "ann", password: "one", signonRealm: "https://a.example/",
                                        created: 1, modified: 1)
            return LoginSync.Change(key: login.key, profile: profile, realm: login.signonRealm, username: "ann", login: login, at: 1)
        }
        let pending = SyncedLogins.Pending(changes: changes, profiles: ["Default", here])
        a.waiting.write((try? JSONEncoder().encode(pending)) ?? Data(), key: a.key)
        a.relaunch()
        expect(SyncedLogins.read(profile: here, root: a.chromium, key: a.key, known: [], again: 0)?.logins.map(\.password) == ["one"], "the profile's password is there")
        expect(!FileManager.default.fileExists(atPath: a.chromium.appendingPathComponent(gone).path), "a profile this Mac doesn't have isn't made")
        guard case .open(let bytes) = a.waiting.read(keys: [a.key]), let left = try? JSONDecoder().decode(SyncedLogins.Pending.self, from: bytes)
        else { return expect(false, "what couldn't be written waits on") }
        expect(left.changes.map(\.profile) == [gone], "and its password waits")
        // A password changed here after the other Mac's change stays.
        let file = SyncedLogins.file(profile: here, root: a.chromium)
        var older = changes[0]
        older.login?.password = "older"
        older.at = 0
        expect(SyncedLogins.apply([older], to: file, key: a.key), "an older change is done with")
        expect(SyncedLogins.read(profile: here, root: a.chromium, key: a.key, known: [], again: 0)?.logins.map(\.password) == ["one"], "and changes nothing")
    }

    private static func aCodeMovesToTheKeychainWithThePasswords(_ data: URL) {
        let (a, _) = macs(data, "keychain")
        a.look()
        a.library.turnOn()
        let code = a.library.code, new = ChromiumCrypto.key(fromSecret: "the Keychain's")
        a.relaunch(keys: [new, a.key])
        a.look()
        expect(a.library.code == code && code != nil, "the code opens with the key it was kept with before")
        a.relaunch(keys: [new])
        a.look()
        expect(a.library.code == code, "and is kept with the new one from then on")
        a.relaunch(keys: [ChromiumCrypto.key(fromSecret: "neither")])
        a.look()
        expect(a.library.codeState == .locked && a.library.code == nil, "a code this Mac can't open is said, not made anew")
    }
}
