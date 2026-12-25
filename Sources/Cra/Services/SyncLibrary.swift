import CryptoKit
import Foundation
import Observation

/// What syncs between Macs besides the bundle (SyncMacFile): the Boosts, and the Archive where CloudKit doesn't carry it;
/// with a sync code on both Macs (SyncVault), also the history and the passwords Cra saved, encrypted on this Mac. Each Mac
/// writes files of its own beside the bundle and merges the others', so whichever moves the folder (iCloud Drive, Dropbox,
/// CloudKit) only ever carries files. SettingsSyncService calls `look` after its own look at the bundle.
///
/// Reading, decrypting and writing are done off the main thread; the rules are CraCore's (BoostSync, ArchiveSync,
/// HistorySync, LoginSync).
@MainActor
@Observable
final class SyncLibrary {
    enum CodeState: Equatable {
        /// Passwords and history stay on this Mac.
        case off
        case on
        /// Another Mac sends them, and this Mac has no code yet.
        case asks
        /// Another Mac sends them with a code that isn't this Mac's.
        case differs
        /// This Mac has a code its Keychain doesn't give out.
        case locked
    }

    enum Entered: Equatable { case taken, notACode, notTheOtherMacs, notSaved }

    private(set) var codeState = CodeState.off
    /// This Mac's sync code, to show and to enter on the other Mac.
    private(set) var code: String?

    /// The Boosts here, with the one New Boost just made; nil: a harness without them.
    @ObservationIgnored var boosts: (() -> (all: [Boost], unfinished: UUID?))?
    @ObservationIgnored var takeBoosts: ([Boost]) -> Void = { _ in }
    /// Deletes a page from a profile's Chromium history (its folder, nil for Default). False while that profile isn't loaded.
    @ObservationIgnored var deletePage: (_ url: String, _ profilePath: String?) -> Bool = { _, _ in true }
    /// This Mac wrote or removed a file in the sync folder: CloudKit sends it now rather than at the next poll.
    @ObservationIgnored var wrote: () -> Void = {}
    /// Something changed that a look should take up now: the service calls `look`, if this Mac syncs.
    @ObservationIgnored var askForLook: () -> Void = {}

    private let store: SidebarStore
    private let clock: Scheduler
    private let device: String
    private let home: URL
    private let chromium: URL
    private let pendingFile: SyncLocalFile
    /// The key this Mac's passwords are kept with, and the ones they may still have. nil: the Keychain didn't give it out.
    private let localKeys: @Sendable () -> [Data]?
    /// Runs the first off the main thread and the second on it after; at once with a test's clock.
    @ObservationIgnored private let work: @MainActor (@escaping @Sendable () -> Void, @escaping @MainActor () -> Void) -> Void

    @ObservationIgnored private var vault: SyncVault?
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again: (folder: URL, archive: Bool)?
    /// Turned on, off or another code while a look was out: what it brings back is dropped.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var lastFolder: URL?

    @ObservationIgnored private var peers: [String: Peer] = [:]
    /// The hash of what this Mac's files hold, before encryption.
    @ObservationIgnored private var sent: [SyncMacFile: String] = [:]

    @ObservationIgnored private var boostLedger = BoostSync.Ledger()
    @ObservationIgnored private var boostsLooked: (all: [Boost], unfinished: UUID?)?
    @ObservationIgnored private var archiveLocal = ArchiveSync.Local()
    @ObservationIgnored private var archiveLooked: [ArchivedItem]?
    @ObservationIgnored private var deleted = HistorySync.Deleted()
    @ObservationIgnored private var historySent: (version: Int, at: Date)?
    /// Pages deleted on another Mac in a profile that isn't loaded yet.
    @ObservationIgnored private var undeleted: [(url: String, path: String?)] = []
    @ObservationIgnored private var logins = LoginSync.State()
    /// The state to go back to when what waits for the next launch wasn't saved.
    @ObservationIgnored private var loginsSaved = LoginSync.State()
    @ObservationIgnored private var loginStamps: [String: [FileStamp?]] = [:]

    /// Another Mac's file as it was last read.
    private struct Peer {
        enum Content {
            case boosts(BoostSync.Ledger), archive(ArchiveSync.Payload), history(HistorySync.Payload), passwords(LoginSync.Ledger)
            /// Encrypted, and not opened: whose code it has.
            case sealed(String)
            case unreadable

            var boosts: BoostSync.Ledger? { if case .boosts(let ledger) = self { return ledger }; return nil }
            var archive: ArchiveSync.Payload? { if case .archive(let payload) = self { return payload }; return nil }
            var history: HistorySync.Payload? { if case .history(let payload) = self { return payload }; return nil }
            var passwords: LoginSync.Ledger? { if case .passwords(let ledger) = self { return ledger }; return nil }
            var sealedWith: String? { if case .sealed(let id) = self { return id }; return nil }
        }

        var kind: SyncMacFile
        var stamp: FileStamp
        var content: Content
    }

    /// Carries a value from the work off the main thread back; only one of the two threads touches it at a time.
    private final class Box<Value>: @unchecked Sendable {
        var value: Value
        init(_ value: Value) { self.value = value }
    }

    init(store: SidebarStore, clock: Scheduler, device: String, home: URL = AppPaths.file("MacSync"), chromium: URL = AppPaths.chromiumCache,
         pending: SyncLocalFile = SyncedLogins.pendingFile,
         localKeys: @escaping @Sendable () -> [Data]? = { SafeStorage.key.map { [$0, SafeStorage.mockKey] } }) {
        self.store = store
        self.clock = clock
        self.device = device
        self.home = home
        self.chromium = chromium
        self.localKeys = localKeys
        pendingFile = pending
        if clock is LiveScheduler {
            work = { job, done in
                DispatchQueue.global(qos: .utility).async {
                    job()
                    DispatchQueue.main.async { MainActor.assumeIsolated { done() } }
                }
            }
        } else {
            work = { job, done in job(); done() }
        }
        store.historyDeleted = { [weak self] in self?.noteDeleted($0) }
    }
}

extension SyncLibrary {
    // MARK: What this Mac keeps

    private var codeFile: SyncLocalFile { SyncLocalFile(url: home.appendingPathComponent("code.box")) }
    private var loginsFile: URL { home.appendingPathComponent("passwords.box") }
    private var boostsFile: URL { home.appendingPathComponent("boosts.json") }
    private var archiveFile: URL { home.appendingPathComponent("archive.json") }
    private var deletedFile: URL { home.appendingPathComponent("history.json") }
    private static let loginsName = "passwords"

    private static func decode<Value: Decodable>(_ type: Value.Type, _ url: URL) -> Value? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private static func encode(_ value: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(value)) ?? Data()
    }

    nonisolated private static func pageHash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// Once, at the first look or before the code is changed: the code asks the Keychain.
    private func load(then: @escaping @MainActor () -> Void) {
        guard !loaded else { return then() }
        let file = codeFile, keys = localKeys, loginsFile = loginsFile
        let found = Box((code: SyncLocalFile.Found.none, logins: LoginSync.State?.none))
        work({
            guard FileManager.default.fileExists(atPath: file.url.path) else { return }
            guard let keys = keys() else { found.value.code = .locked; return }
            found.value.code = file.read(keys: keys)
            guard case .open(let text) = found.value.code, let vault = SyncVault(code: String(decoding: text, as: UTF8.self)) else { return }
            // Written again with today's key, once the passwords moved to the Keychain.
            if SyncVault.openLocally((try? Data(contentsOf: file.url)) ?? Data(), key: keys[0], name: file.url.lastPathComponent) == nil {
                file.write(text, key: keys[0])
            }
            found.value.logins = (try? Data(contentsOf: loginsFile)).flatMap { vault.open($0, name: Self.loginsName) }
                .flatMap { try? JSONDecoder().decode(LoginSync.State.self, from: $0) }
        }, { [weak self] in
            guard let self else { return }
            if !loaded {
                loaded = true
                boostLedger = Self.decode(BoostSync.Ledger.self, boostsFile) ?? .init()
                archiveLocal = Self.decode(ArchiveSync.Local.self, archiveFile) ?? .init()
                if let kept = Self.decode(HistorySync.Deleted.self, deletedFile) {
                    let now = deleted
                    deleted = kept
                    deleted.add(now)
                }
                if case .open(let text) = found.value.code { vault = SyncVault(code: String(decoding: text, as: UTF8.self)) }
                logins = found.value.logins ?? .init()
                loginsSaved = logins
                code = vault?.code
                codeState = vault != nil ? .on : found.value.code == .none ? .off : .locked
            }
            then()
        })
    }

    // MARK: The code

    /// Passwords and history sync from now on, with a new code to enter on the other Mac. Asks for the other Mac's
    /// instead (`asks`) when one sends them already.
    func turnOn() {
        load { [weak self] in
            guard let self, vault == nil else { return }
            if otherCodes.isEmpty { _ = use(SyncVault()) } else { codeState = .asks }
        }
    }

    /// The other Mac's code, typed here.
    func enter(_ text: String, done: @escaping @MainActor (Entered) -> Void) {
        guard let typed = SyncVault(code: text) else { return done(.notACode) }
        load { [weak self] in
            guard let self else { return }
            guard otherCodes.isEmpty || otherCodes.contains(typed.id) else { return done(.notTheOtherMacs) }
            done(use(typed) ? .taken : .notSaved)
        }
    }

    private func use(_ new: SyncVault) -> Bool {
        guard let key = localKeys()?.first, codeFile.write(Data(new.code.utf8), key: key) else {
            CraLog.fault("sync: the sync code wasn't saved")
            return false
        }
        generation += 1
        vault = new
        code = new.code
        codeState = .on
        forgetSealed()
        CraLog.note("sync: passwords and history sync with code \(new.id.prefix(6))")
        askForLook()
        return true
    }

    /// Passwords and history stay on this Mac: its encrypted files leave the sync folder, and the code is forgotten. What
    /// other Macs sent stays, and so does what they have.
    func turnOff() {
        load { [weak self] in
            guard let self else { return }
            generation += 1
            vault = nil
            code = nil
            codeState = .off
            logins = .init()
            loginsSaved = .init()
            deleted = .init()
            forgetSealed()
            let fm = FileManager.default
            for url in [codeFile.url, loginsFile, deletedFile, pendingFile.url] { try? fm.removeItem(at: url) }
            if let lastFolder {
                for kind in SyncMacFile.encrypted { try? fm.removeItem(at: lastFolder.appendingPathComponent(kind.name(device: device))) }
            }
            CraLog.note("sync: passwords and history no longer sync from this Mac")
            wrote()
        }
    }

    /// The encrypted files are read, and written, anew.
    private func forgetSealed() {
        peers = peers.filter { !SyncMacFile.encrypted.contains($0.value.kind) }
        for kind in SyncMacFile.encrypted { sent[kind] = nil }
        historySent = nil
        loginStamps = [:]
    }

    /// Whose codes the other Macs' files have that this Mac's doesn't open.
    private var otherCodes: Set<String> {
        Set(peers.values.compactMap(\.content.sealedWith))
    }

    // MARK: A look

    /// Reads what other Macs wrote, merges it in, and writes what changed here. `archive`: CloudKit doesn't carry the
    /// Archive, so it goes as a file. One look at a time; one asked for meanwhile runs after.
    func look(in folder: URL, archive: Bool) {
        guard !running else { again = (folder, archive); return }
        running = true
        if folder != lastFolder {
            sent = [:]
            peers = [:]
        }
        lastFolder = folder
        load { [weak self] in self?.read(folder, archive: archive) }
    }

    /// Sync was turned off. What this Mac knows of the others stays, so that what changed here meanwhile is told from what
    /// changed there when it is turned on again.
    func stop() {
        generation += 1
        lastFolder = nil
        again = nil
    }

    private struct Read {
        var peers: [String: Peer] = [:]
        var changed: Set<SyncMacFile> = []
        var own: Set<String> = []
        var stores: [String: LoginSync.Store]?
        var stamps: [String: [FileStamp?]] = [:]
        var waiting: [LoginSync.Change] = []
        var keys: [Data]?
    }

    private func read(_ folder: URL, archive: Bool) {
        let generation = generation, device = device, vault = vault, known = peers, chromium = chromium, pendingFile = pendingFile, keys = localKeys
        let profiles = ["Default"] + store.profiles.map(\.directoryName)
        let stamps = loginStamps, first = sent[.passwords] == nil
        let knownLogins = vault == nil ? [:] : Dictionary(grouping: logins.ledger.live.subtracting(logins.absent), by: { String($0.prefix { $0 != "\n" }) }).mapValues { Set($0) }
        let found = Box(Read())
        work({
            var read = Read()
            Self.readPeers(in: folder, device: device, vault: vault, known: known, into: &read)
            defer { found.value = read }
            guard vault != nil else { return }
            read.stamps = Dictionary(uniqueKeysWithValues: profiles.map { ($0, SyncedLogins.stamps(profile: $0, root: chromium)) })
            guard first || read.changed.contains(.passwords) || read.stamps != stamps, let all = keys(), let key = all.first else { return }
            // What waits can't be told apart from what was deleted when it can't be read: then nothing is said of passwords.
            switch pendingFile.read(keys: all) {
            case .none: break
            case .open(let data): read.waiting = (try? JSONDecoder().decode(SyncedLogins.Pending.self, from: data))?.changes ?? []
            case .locked: return
            }
            var stores: [String: LoginSync.Store] = [:]
            for profile in profiles {
                stores[profile] = SyncedLogins.read(profile: profile, root: chromium, key: key, known: knownLogins[profile, default: []]
                    .subtracting(read.waiting.map(\.key)))
            }
            read.stores = stores
            read.keys = all
        }, { [weak self] in
            guard let self else { return }
            guard generation == self.generation else { return finish() }
            merge(found.value, folder: folder, archive: archive)
        })
    }

    /// Every other Mac's files, the ones that changed since read anew. One iCloud hasn't downloaded is asked for, and what
    /// was known of it stays.
    nonisolated private static func readPeers(in folder: URL, device: String, vault: SyncVault?, known: [String: Peer], into read: inout Read) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return }
        for name in Set(names.compactMap { SyncMacFile.parse($0) != nil ? $0 : SyncMacFile.name(placeholder: $0) }).sorted() {
            guard let (kind, writer) = SyncMacFile.parse(name) else { continue }
            guard writer != device else { read.own.insert(name); continue }
            read.peers[name] = known[name]
            let url = folder.appendingPathComponent(name)
            let status = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus
            if !names.contains(name) || (status ?? .current) != .current {
                try? fm.startDownloadingUbiquitousItem(at: url)
                continue
            }
            guard let stamp = FileStamp(url), stamp != known[name]?.stamp, let data = SettingsSyncService.coordinatedRead(name, in: folder) else { continue }
            let content = decode(data, kind: kind, name: name, vault: vault)
            // Half a file, or a newer Cra's: what was known of it stays until the next one.
            if case .unreadable = content, let before = known[name] {
                read.peers[name] = Peer(kind: kind, stamp: stamp, content: before.content)
                continue
            }
            read.peers[name] = Peer(kind: kind, stamp: stamp, content: content)
            read.changed.insert(kind)
        }
    }

    nonisolated private static func decode(_ data: Data, kind: SyncMacFile, name: String, vault: SyncVault?) -> Peer.Content {
        let decoder = JSONDecoder()
        switch kind {
        case .boosts: return (try? decoder.decode(BoostSync.Ledger.self, from: data)).map { .boosts($0) } ?? .unreadable
        case .archive: return ArchiveSync.decode(data).map { .archive($0) } ?? .unreadable
        case .passwords, .history:
            guard let id = SyncVault.id(of: data) else { return .unreadable }
            guard let vault, vault.id == id else { return .sealed(id) }
            guard let plain = vault.open(data, name: name) else { return .unreadable }
            if kind == .history { return (try? decoder.decode(HistorySync.Payload.self, from: plain)).map { .history($0) } ?? .unreadable }
            return (try? decoder.decode(LoginSync.Ledger.self, from: plain)).map { .passwords($0) } ?? .unreadable
        }
    }

    // MARK: Merging

    private var peersInOrder: [Peer] { peers.sorted { $0.key < $1.key }.map { $0.value } }

    /// What goes to disk after a merge, in this order: a step that fails stops the ones after it, which rest on it.
    private struct Write {
        var kind: SyncMacFile
        var plain: () -> Data
        /// What this Mac keeps of it.
        var local: (@Sendable (Data) -> Bool)?
        /// Whether a file is written when this Mac has none in the folder.
        var creates: Bool
    }

    private func merge(_ read: Read, folder: URL, archive: Bool) {
        peers = read.peers
        for kind in SyncMacFile.allCases where !read.own.contains(kind.name(device: device)) { sent[kind] = nil }
        if vault != nil { codeState = otherCodes.isEmpty ? .on : .differs } else if codeState != .locked { codeState = otherCodes.isEmpty ? .off : .asks }
        var writes: [Write] = []
        mergeBoosts(changed: read.changed.contains(.boosts), into: &writes)
        if archive { mergeArchive(changed: read.changed.contains(.archive), into: &writes) }
        if vault != nil {
            mergeHistory(changed: read.changed.contains(.history), into: &writes)
            mergeLogins(read, into: &writes)
        }
        write(writes, to: folder)
    }

    private func mergeBoosts(changed: Bool, into writes: inout [Write]) {
        guard let here = boosts?() else { return }
        guard changed || sent[.boosts] == nil || here.all != boostsLooked?.all || here.unfinished != boostsLooked?.unfinished else { return }
        let others = peersInOrder.compactMap(\.content.boosts)
        let merged = BoostSync.sync(here.all, unfinished: here.unfinished, ledger: boostLedger, others: others, now: clock.now)
        boostLedger = merged.ledger
        if merged.boosts != here.all { takeBoosts(merged.boosts) }
        boostsLooked = (merged.boosts, here.unfinished)
        let ledger = merged.ledger, file = boostsFile
        writes.append(Write(kind: .boosts, plain: { ledger.encoded() }, local: { SyncLocalFile.write($0, to: file) }, creates: !ledger.entries.isEmpty))
    }

    /// As SettingsSyncService.syncArchive does with CloudKit's one record. A tab open here stays out of this Mac's Archive,
    /// and needs no mention: the Mac that archived it has it in a file of its own.
    private func mergeArchive(changed: Bool, into writes: inout [Write]) {
        guard changed || sent[.archive] == nil || store.archive != archiveLooked else { return }
        let now = clock.now, before = store.archive
        var archive = before
        var gone = ArchiveSync.gone(seen: archiveLocal.seen, after: archive, known: archiveLocal.goneByID, now: now)
        let since = now.addingTimeInterval(-ArchiveSync.window)
        for var theirs in peersInOrder.compactMap(\.content.archive) {
            // A file of a Mac that was off for weeks: its older entries would leave again as they came.
            theirs.entries.removeAll { $0.archivedAt < since }
            let open = Set(theirs.entries.map(\.id).filter { store.items[$0] != nil })
            let merged = ArchiveSync.merge(local: archive, gone: gone, remote: theirs, inSidebar: open, now: now)
            (archive, gone) = (merged.archive, merged.gone)
        }
        if archive != before {
            store.takeSyncedArchive(archive)
            CraLog.note("sync: Archive merged, \(before.count) entries to \(archive.count)")
        }
        archiveLooked = store.archive
        archiveLocal = ArchiveSync.Local(archive: archive, gone: gone, now: now)
        _ = SyncLocalFile.write(Self.encode(archiveLocal), to: archiveFile)
        let payload = ArchiveSync.payload(archive: archive, gone: gone, now: now)
        writes.append(Write(kind: .archive, plain: { ArchiveSync.encode(payload) }, creates: !payload.entries.isEmpty || !payload.gone.isEmpty))
    }

    private func mergeHistory(changed: Bool, into writes: inout [Write]) {
        let now = clock.now
        undeleted.removeAll { deletePage($0.url, $0.path) }
        if changed {
            let others = peersInOrder.compactMap(\.content.history)
            let merged = HistorySync.merge(store.history, deleted: deleted, others: others, full: SidebarStore.historyTrimTarget, now: now, hash: Self.pageHash)
            if merged.deleted != deleted {
                deleted = merged.deleted
                _ = SyncLocalFile.write(Self.encode(deleted), to: deletedFile)
            }
            if !merged.changed.isEmpty || !merged.removed.isEmpty {
                store.takeSyncedHistory(merged)
                CraLog.note("sync: history took \(merged.new.count) pages from other Macs, \(merged.removed.count) deleted there")
            }
            for page in merged.removed {
                for profile in page.profiles ?? [CommandBarProfileScope.key(nil)] {
                    guard let path = path(ofProfile: profile) else { continue }
                    if !deletePage(page.url, path.path) { undeleted.append((page.url, path.path)) }
                }
            }
            addToChromium(merged.new)
        }
        // A visit changes it, so a page here goes up within `sendInterval`; a deletion at once (noteDeleted).
        let due = historySent.map { $0.version != store.historyVersion && now.timeIntervalSince($0.at) >= HistorySync.sendInterval } ?? true
        guard due || sent[.history] == nil else { return }
        historySent = (store.historyVersion, now)
        let entries = Array(store.history.values), deleted = deleted
        writes.append(Write(kind: .history, plain: { HistorySync.payload(entries, deleted: deleted, now: now).encoded() }, creates: true))
    }

    /// A profile's Chromium folder as history names the profile, nil for one this Mac doesn't have.
    private func path(ofProfile key: String) -> (id: UUID?, path: String?)? {
        if key == CommandBarProfileScope.key(nil) { return (nil, nil) }
        guard let id = UUID(uuidString: key), let path = store.profilePath(profile: id) else { return nil }
        return (id, path)
    }

    /// Pages from other Macs go into the profiles' Chromium history as an import's do (WholeHistoryImport), so ⌘Y lists
    /// them; ones it has stay as they are.
    private func addToChromium(_ entries: [HistoryEntry]) {
        var files: [UUID?: [WholeHistoryImport.Page]] = [:]
        for entry in entries {
            let page = WholeHistoryImport.Page(url: entry.url, title: entry.title, visitCount: max(1, entry.visitCount),
                                               lastVisitTime: LoginSync.chromiumTime(entry.lastVisit))
            for profile in entry.profiles ?? [CommandBarProfileScope.key(nil)] {
                if let found = path(ofProfile: profile) { files[found.id, default: []].append(page) }
            }
        }
        guard !files.isEmpty, SidebarStore.wholeHistory.engine != nil else { return }
        let folder = AppPaths.file(WholeHistoryImport.folder), jobs = Box(files)
        SidebarStore.wholeHistory.copying += 1
        work({
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (profile, pages) in jobs.value { _ = SQLite.write(pages, to: folder.appendingPathComponent(WholeHistoryImport.Job(profile: profile).fileName)) }
        }, { [weak self] in
            SidebarStore.wholeHistory.copying -= 1
            self?.store.takeWholeHistory()
        })
    }

    private func noteDeleted(_ deletion: SidebarStore.HistoryDeletion) {
        guard vault != nil || (!loaded && FileManager.default.fileExists(atPath: codeFile.url.path)) else { return }
        switch deletion {
        case .pages(let urls, let before, let after): deleted.note(urls, before: before, after: after, now: clock.now, hash: Self.pageHash)
        case .range(let range): deleted.note(range, now: clock.now)
        }
        historySent = nil
        guard loaded else { return }
        _ = SyncLocalFile.write(Self.encode(deleted), to: deletedFile)
        // After the store is done deleting.
        _ = clock.after(1) { [weak self] in self?.askForLook() }
    }

    private func mergeLogins(_ read: Read, into writes: inout [Write]) {
        guard let vault, let stores = read.stores, let keys = read.keys, let key = keys.first else { return }
        loginStamps = read.stamps
        let others = peersInOrder.compactMap(\.content.passwords)
        let merged = LoginSync.sync(logins, stores: stores, waiting: read.waiting, others: others, now: clock.now)
        if merged.waiting.count != read.waiting.count {
            CraLog.note("sync: \(merged.waiting.count) password changes from other Macs wait for the next launch")
        }
        logins = merged.state
        let pending = SyncedLogins.Pending(changes: merged.waiting, profiles: stores.keys.sorted() + store.profiles.map(\.directoryName))
        let changed = merged.waiting != read.waiting
        let state = Box(merged.state), pendingFile = pendingFile, loginsFile = loginsFile
        // What waits first: a state that knows a password this Mac's store hasn't, with nothing waiting, reads as deleted here.
        writes.append(Write(kind: .passwords, plain: { state.value.ledger.encoded() }, local: { _ in
            if changed {
                if pending.changes.isEmpty {
                    try? FileManager.default.removeItem(at: pendingFile.url)
                } else {
                    guard let data = try? JSONEncoder().encode(pending), pendingFile.write(data, key: key) else { return false }
                }
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            guard let plain = try? encoder.encode(state.value), let sealed = vault.seal(plain, name: Self.loginsName) else { return false }
            return SyncLocalFile.write(sealed, to: loginsFile)
        }, creates: true))
    }

    // MARK: Writing

    private func write(_ writes: [Write], to folder: URL) {
        guard !writes.isEmpty else { return finish() }
        let generation = generation, vault = vault, device = device, sent = sent, jobs = Box(writes)
        let done = Box((sent: [SyncMacFile: String](), wrote: [String](), failed: Set<SyncMacFile>()))
        work({
            for job in jobs.value {
                let plain = job.plain(), hash = Self.hashed(plain), name = job.kind.name(device: device)
                if let local = job.local, !local(plain) {
                    done.value.failed.insert(job.kind)
                    continue
                }
                guard hash != sent[job.kind] else { continue }
                let sealed = SyncMacFile.encrypted.contains(job.kind)
                let there = SettingsSyncService.coordinatedRead(name, in: folder)
                if there == nil, !job.creates { continue }
                // After a launch: the file may hold this already.
                if let there, (sealed ? vault?.open(there, name: name) : there) == plain { done.value.sent[job.kind] = hash; continue }
                do {
                    guard let data = sealed ? vault?.seal(plain, name: name) : plain else { continue }
                    try SettingsSyncService.coordinatedWrite(data, to: name, in: folder)
                    done.value.sent[job.kind] = hash
                    done.value.wrote.append(job.kind.rawValue)
                } catch {
                    done.value.failed.insert(job.kind)
                }
            }
        }, { [weak self] in
            guard let self else { return }
            if done.value.failed.contains(.passwords) { logins = loginsSaved } else { loginsSaved = logins }
            if generation != self.generation {
                // Turned off meanwhile: what was just written goes again.
                if self.vault == nil {
                    for kind in SyncMacFile.encrypted { try? FileManager.default.removeItem(at: folder.appendingPathComponent(kind.name(device: device))) }
                    for url in [loginsFile, pendingFile.url] { try? FileManager.default.removeItem(at: url) }
                }
                return finish()
            }
            self.sent.merge(done.value.sent) { _, new in new }
            for kind in done.value.failed { self.sent[kind] = nil }
            if done.value.failed.contains(.passwords) { loginStamps = [:] }
            if done.value.failed.contains(.history) { historySent = nil }
            if !done.value.failed.isEmpty { CraLog.note("sync: not written: \(done.value.failed.map(\.rawValue).sorted().joined(separator: ", "))") }
            if !done.value.wrote.isEmpty {
                CraLog.note("sync: wrote \(done.value.wrote.joined(separator: ", "))")
                wrote()
            }
            finish()
        })
    }

    nonisolated private static func hashed(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    private func finish() {
        running = false
        if let next = again {
            again = nil
            look(in: next.folder, archive: next.archive)
        }
    }

    // MARK: Readout

    /// The `cra://debug?sync=` readout's part: nothing of what is in the files.
    var readout: String {
        "code=\(codeState) boosts=\(boostLedger.live.count) peers=\(peers.count) deletedPages=\(deleted.pages.count) passwords=\(logins.ledger.live.count)"
    }
}
