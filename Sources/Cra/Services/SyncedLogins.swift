import Foundation
import SQLite3

/// Chromium's saved passwords read for sync, and what other Macs changed written into them (LoginSync decides). Chromium
/// keeps "Login Data" to itself while it runs: it is read from a copy, and written only in main.swift, before Chromium
/// starts, as an import's passwords are (CredentialImport).
enum SyncedLogins {
    /// What waits for the next launch, sealed for this Mac.
    struct Pending: Codable {
        var changes: [LoginSync.Change] = []
        /// The profiles this Mac has: only they get a store made for them.
        var profiles: [String] = []
    }

    static var pendingFile: SyncLocalFile { SyncLocalFile(url: AppPaths.file("synced-passwords.box")) }

    static func file(profile: String, root: URL) -> URL {
        root.appendingPathComponent(profile, isDirectory: true).appendingPathComponent("Login Data")
    }

    /// The store and its journals, to tell whether it changed since it was read.
    static func stamps(profile: String, root: URL) -> [FileStamp?] {
        let path = file(profile: profile, root: root).path
        return ["", "-wal", "-journal"].map { FileStamp(URL(fileURLWithPath: path + $0)) }
    }

    /// A profile's passwords; nil when there is no store or it can't be read whole, which says nothing of what is in it.
    /// `known`: the ones synced before. One of them that isn't there is looked for a second time, a moment later: the copy
    /// may have been made while Chromium was writing.
    static func read(profile: String, root: URL, key: Data, known: Set<String>, again: TimeInterval = 1) -> LoginSync.Store? {
        guard let first = readOnce(profile: profile, root: root, key: key) else { return nil }
        let there = Set(first.logins.map(\.key)).union(first.unreadable)
        guard !known.isSubset(of: there) else { return first }
        Thread.sleep(forTimeInterval: again)
        guard var second = readOnce(profile: profile, root: root, key: key) else { return nil }
        second.unreadable.formUnion(there.subtracting(second.logins.map(\.key)))
        return second
    }

    private static func readOnce(profile: String, root: URL, key: Data) -> LoginSync.Store? {
        guard let db = SQLiteSnapshot(copying: file(profile: profile, root: root)), db.columns(of: "logins").contains("date_password_modified"),
              let rows = db.allRows("""
                SELECT origin_url, action_url, username_element, username_value, password_element, password_value, signon_realm, scheme,
                       date_created, date_password_modified FROM logins WHERE blacklisted_by_user = 0
                """) else { return nil }
        var store = LoginSync.Store(logins: [])
        for row in rows {
            guard let realm = row["signon_realm"] as? String, !realm.contains("\n") else { continue }
            let username = row["username_value"] as? String ?? ""
            guard !username.contains("\n") else { continue }
            guard let blob = row["password_value"] as? Data, let plain = ChromiumCrypto.decrypt(blob, key: key),
                  let password = String(data: plain, encoding: .utf8), !password.isEmpty else {
                // A sign-in through another account (no password of its own), or one this key doesn't open.
                store.unreadable.insert(LoginSync.key(profile: profile, realm: realm, username: username))
                continue
            }
            let created = row["date_created"] as? Int64 ?? 0
            store.logins.append(LoginSync.Login(profile: profile, originURL: row["origin_url"] as? String ?? realm, actionURL: row["action_url"] as? String ?? "",
                                                usernameElement: row["username_element"] as? String ?? "", username: username,
                                                passwordElement: row["password_element"] as? String ?? "", password: password, signonRealm: realm,
                                                scheme: row["scheme"] as? Int64 ?? 0, created: created,
                                                modified: max(created, row["date_password_modified"] as? Int64 ?? 0)))
        }
        return store
    }

    // MARK: Before Chromium starts

    /// Called from main.swift. What can't be written (a store another process holds, a profile's not made yet) waits on.
    static func applyPending(root: URL, file pendingFile: SyncLocalFile = pendingFile,
                             keys: () -> [Data]? = { SafeStorage.key.map { [$0, SafeStorage.mockKey] } }) {
        guard FileManager.default.fileExists(atPath: pendingFile.url.path), let keys = keys(), let key = keys.first,
              case .open(let data) = pendingFile.read(keys: keys),
              var pending = try? JSONDecoder().decode(Pending.self, from: data) else { return }
        var left: [LoginSync.Change] = []
        for (profile, changes) in Dictionary(grouping: pending.changes, by: \.profile) {
            let file = file(profile: profile, root: root)
            if profile != "Default", pending.profiles.contains(profile), LoginSync.isProfileFolder(profile), changes.contains(where: { $0.login != nil }) {
                CredentialImport.createDatabase(file, like: Self.file(profile: "Default", root: root))
            }
            if !LoginSync.isProfileFolder(profile) || !apply(changes, to: file, key: key) { left += changes }
        }
        pending.changes = left.sorted { $0.key < $1.key }
        if left.isEmpty {
            try? FileManager.default.removeItem(at: pendingFile.url)
        } else if let data = try? JSONEncoder().encode(pending) {
            pendingFile.write(data, key: key)
        }
    }

    /// All of them or none. A password changed here after the other Mac's change stays as it is.
    static func apply(_ changes: [LoginSync.Change], to file: URL, key: Data) -> Bool {
        guard let db = CredentialImport.open(file) else { return false }
        defer { sqlite3_close(db) }
        // A password's notes go with it.
        sqlite3_exec(db, "PRAGMA foreign_keys = ON", nil, nil, nil)
        return CredentialImport.transaction(db) {
            let inserter = CredentialImport.TableInserter(db: db, table: "logins", orIgnore: false)
            defer { inserter.finish() }
            for change in changes {
                func quoted(_ text: String) -> String { "'\(text.replacingOccurrences(of: "'", with: "''"))'" }
                let same = "signon_realm = \(quoted(change.realm)) AND username_value = \(quoted(change.username)) AND blacklisted_by_user = 0"
                let (rows, complete) = SQLite.read(db, "SELECT max(date_created, date_password_modified) AS at FROM logins WHERE \(same)")
                guard complete else { return false }
                if rows.contains(where: { ($0["at"] as? Int64 ?? 0) > change.at }) { continue }
                guard let login = change.login else {
                    if sqlite3_exec(db, "DELETE FROM logins WHERE \(same)", nil, nil, nil) != SQLITE_OK { return false }
                    continue
                }
                let encrypted = ChromiumCrypto.encrypt(Data(login.password.utf8), key: key)
                if !rows.isEmpty {
                    var stmt: OpaquePointer?
                    guard sqlite3_prepare_v2(db, "UPDATE logins SET password_value = ?, date_password_modified = ? WHERE \(same)", -1, &stmt, nil) == SQLITE_OK
                    else { return false }
                    SQLite.bind(stmt, [encrypted, change.at])
                    let done = sqlite3_step(stmt) == SQLITE_DONE
                    sqlite3_finalize(stmt)
                    if !done { return false }
                    continue
                }
                // "Never save" for the site, on this Mac, gives way to a password saved on the other.
                let never = "signon_realm = \(quoted(change.realm)) AND username_value = \(quoted(change.username)) AND blacklisted_by_user = 1"
                if sqlite3_exec(db, "DELETE FROM logins WHERE \(never)", nil, nil, nil) != SQLITE_OK { return false }
                let ok = inserter.insert([
                    "origin_url": login.originURL, "action_url": login.actionURL, "username_element": login.usernameElement,
                    "username_value": login.username, "password_element": login.passwordElement, "password_value": encrypted,
                    "submit_element": "", "signon_realm": login.signonRealm, "date_created": login.created, "blacklisted_by_user": false,
                    "scheme": SavedLoginScheme.forImport(source: login.scheme, realm: login.signonRealm), "password_type": Int64(0),
                    "times_used": Int64(0), "date_password_modified": change.at, "date_last_used": Int64(0),
                ])
                if !ok { return false }
            }
            return true
        }
    }
}
