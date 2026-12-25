import CraCore
import Foundation
import Testing

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private func later(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(seconds) }

/// The files Macs exchange beside the bundle.
struct SyncMacFileTests {
    @Test func namesEachMacsFile() {
        for kind in SyncMacFile.allCases {
            let name = kind.name(device: "0af3-b")
            #expect(SyncMacFile.parse(name)?.kind == kind && SyncMacFile.parse(name)?.device == "0af3-b")
            #expect(SyncMacFile.name(placeholder: ".\(name).icloud") == name)
            #expect(SyncMacFile.deviceOfOwnFile(name) == "0af3-b" && SyncMacFile.ownFiles(of: "0af3-b").contains(name))
            // Never one of the bundle's own, which an older Cra checks file by file.
            #expect(!CloudSync.isBundlePath(name) && !PhonePins.isFileName(name))
        }
        for name in ["mac-boosts-.json", "mac-cookies-a.json", "mac-boosts-a (conflict).json", "mac-boosts-../x.json", "phone-pins-a.json", "sync.json"] {
            #expect(SyncMacFile.parse(name) == nil, "\(name)")
        }
        #expect(SyncMacFile.name(placeholder: "mac-boosts-a.json") == nil)
    }

    @Test func passwordsAndHistoryLeaveAMacOnlyEncrypted() {
        #expect(Set(SyncMacFile.encrypted) == [.passwords, .history])
    }
}

struct SyncLedgerTests {
    @Test func theLaterChangeWinsInAnyOrder() {
        var a = SyncLedger<String>(), b = SyncLedger<String>()
        a.note(["x": "a", "y": "same"], now: now)
        b.note(["x": "b", "z": "only b"], now: later(5))
        var ab = a, ba = b
        #expect(ab.merge(b) == ["x", "z"])
        #expect(ba.merge(a) == ["y"])
        #expect(ab == ba && ab.entries["x"]?.value == "b")
        #expect(ab.merge(ba).isEmpty, "merging again changes nothing")
        #expect(ab.encoded() == ba.encoded(), "so neither Mac writes again")
    }

    @Test func aDeletionTravelsAndStays() {
        var a = SyncLedger<String>()
        a.note(["x": "1"], now: now)
        var b = a
        let old = a
        a.note([:], missing: ["x"], now: later(10))
        #expect(b.merge(a) == ["x"] && b.live.isEmpty)
        b.merge(old)
        #expect(b.live.isEmpty, "a Mac away since before doesn't bring it back")
        b.note(["x": "2"], now: later(20))
        #expect(a.merge(b) == ["x"] && a.live == ["x"], "made again after, it is there again")
    }

    @Test func aChangeHereIsLaterThanWhatItReplacedAlsoWithASlowClock() {
        var a = SyncLedger<String>()
        a.note(["x": "1"], now: later(3600))
        var b = a
        b.note(["x": "2"], now: now)
        #expect(a.merge(b) == ["x"] && a.entries["x"]?.value == "2")
    }

    @Test func atTheSameMomentEveryMacPicksTheSame() {
        var a = SyncLedger<String>(), b = SyncLedger<String>(), c = SyncLedger<String>()
        a.note(["x": "a"], now: now)
        b.note(["x": "b"], now: now)
        c = SyncLedger(entries: ["x": .init(value: nil, at: now)])
        var one = a, two = c
        one.merge(b); one.merge(c)
        two.merge(b); two.merge(a)
        #expect(one == two && one.entries["x"]?.value != nil)
    }

    @Test func anEntryItCantReadIsLeftOutAlone() throws {
        var a = SyncLedger<String>()
        a.note(["x": "1", "y": "2"], now: now)
        #expect(try JSONDecoder().decode(SyncLedger<String>.self, from: a.encoded()) == a)
        let text = String(decoding: a.encoded(), as: UTF8.self).replacingOccurrences(of: "\"1\"", with: "{\"new\":1}")
        #expect(try JSONDecoder().decode(SyncLedger<String>.self, from: Data(text.utf8)).live == ["y"])
    }
}

struct BoostSyncTests {
    private func boost(_ host: String, _ name: String, on: Bool = true) -> Boost {
        var b = Boost(host: host, name: name)
        b.enabled = on
        return b
    }

    /// Two Macs that look at each other's ledger in turn until nothing changes.
    private func settle(_ a: inout (boosts: [Boost], ledger: BoostSync.Ledger), _ b: inout (boosts: [Boost], ledger: BoostSync.Ledger), now: Date) {
        for _ in 0..<3 {
            a = BoostSync.sync(a.boosts, ledger: a.ledger, others: [b.ledger], now: now)
            b = BoostSync.sync(b.boosts, ledger: b.ledger, others: [a.ledger], now: now)
        }
        #expect(a.ledger.encoded() == b.ledger.encoded(), "both Macs settle")
    }

    @Test func boostsEditsAndDeletionsReachTheOtherMac() {
        let one = boost("a.example", "One"), two = boost("b.example", "Two")
        var a = (boosts: [one], ledger: BoostSync.Ledger()), b = (boosts: [two], ledger: BoostSync.Ledger())
        settle(&a, &b, now: now)
        #expect(a.boosts == [one, two] && b.boosts == [two, one], "both have both, each in its own order")
        a.boosts[1].css = "p { color: red }"
        settle(&a, &b, now: later(60))
        #expect(b.boosts.first { $0.id == two.id }?.css == "p { color: red }")
        b.boosts.removeAll { $0.id == one.id }
        settle(&a, &b, now: later(120))
        #expect(a.boosts.map(\.id) == [two.id])
    }

    @Test func oneBoostASiteIsOnAfterBothMacsTurnedOneOn() {
        let one = boost("a.example", "One"), two = boost("a.example", "Two")
        var a = (boosts: [one], ledger: BoostSync.Ledger()), b = (boosts: [two], ledger: BoostSync.Ledger())
        a = BoostSync.sync(a.boosts, ledger: a.ledger, others: [], now: now)
        b = BoostSync.sync(b.boosts, ledger: b.ledger, others: [], now: later(5))
        settle(&a, &b, now: later(10))
        #expect(a.boosts.filter(\.enabled).map(\.id) == [two.id] && b.boosts.filter(\.enabled).map(\.id) == [two.id], "the later one")
    }

    @Test func aBuiltInBoostSendsItsSwitchOnly() throws {
        let builtIn = try #require(BuiltInBoosts.all.first)
        var off = builtIn
        off.enabled = false
        let a = BoostSync.sync([builtIn], ledger: .init(), others: [], now: later(50))
        #expect(a.ledger.entries.isEmpty, "on, as it came, says nothing")
        let b = BoostSync.sync([off], ledger: .init(), others: [a.ledger], now: now)
        #expect(b.ledger.entries[builtIn.id.uuidString]?.value == BoostSync.Item(off: true))
        let after = BoostSync.sync([builtIn], ledger: a.ledger, others: [b.ledger], now: later(60))
        #expect(after.boosts == [off])
        let on = BoostSync.sync([builtIn], ledger: after.ledger, others: [b.ledger], now: later(70))
        #expect(on.boosts == [builtIn] && BoostSync.sync([off], ledger: b.ledger, others: [on.ledger], now: later(80)).boosts == [builtIn])
        // A built-in this version doesn't have isn't taken for one of the user's, nor for deleted.
        #expect(BoostSync.sync([], ledger: b.ledger, others: [], now: later(90)).ledger == b.ledger)
    }

    @Test func aBoostJustBegunWaitsAndALostFileDeletesNothing() {
        let begun = boost("a.example", "New")
        #expect(BoostSync.sync([begun], unfinished: begun.id, ledger: .init(), others: [], now: now).ledger.entries.isEmpty)
        let all = (0..<4).map { boost("s\($0).example", "B\($0)") }
        let ledger = BoostSync.sync(all, ledger: .init(), others: [], now: now).ledger
        let back = BoostSync.sync([], ledger: ledger, others: [], now: later(5))
        #expect(back.ledger.live.count == 4 && Set(back.boosts.map(\.id)) == Set(all.map(\.id)))
    }
}

struct HistorySyncTests {
    private func page(_ url: String, _ at: Date, visits: Int = 1, profiles: [String]? = ["default"], title: String = "") -> HistoryEntry {
        var e = HistoryEntry(url: url, title: title, lastVisit: at, visitCount: visits)
        e.profiles = profiles
        return e
    }

    private func byURL(_ entries: [HistoryEntry]) -> [String: HistoryEntry] { Dictionary(uniqueKeysWithValues: entries.map { ($0.url, $0) }) }
    private func hash(_ text: String) -> String { "#" + String(text.reversed()) }
    private func merge(_ history: [String: HistoryEntry], _ deleted: HistorySync.Deleted = .init(), _ others: [HistorySync.Payload],
                       full: Int = 4800, at: Date = later(100)) -> HistorySync.Merged {
        HistorySync.merge(history, deleted: deleted, others: others, full: full, now: at, hash: hash)
    }

    @Test func aPageVisitedOnOneMacIsInTheOthersHistory() throws {
        let theirs = HistorySync.payload([page("https://a.example/", now, visits: 4, title: "A"), page("https://b.example/", later(-50), profiles: ["work"]),
                                          page("https://old.example/", later(-91 * 86_400))], deleted: .init(), now: now)
        #expect(theirs.entries.map(\.url) == ["https://a.example/", "https://b.example/"], "the last 90 days")
        let mine = byURL([page("https://a.example/", later(-10), visits: 9, profiles: ["work"], title: "Old")])
        let merged = merge(mine, .init(), [theirs])
        #expect(merged.new.map(\.url) == ["https://b.example/"] && merged.removed.isEmpty)
        let a = try #require(merged.changed.first { $0.url == "https://a.example/" })
        #expect(a.lastVisit == now && a.title == "A" && a.visitCount == 9 && a.profiles == ["work", "default"])
        #expect(merge(byURL(merged.changed), merged.deleted, [theirs]).changed.isEmpty, "read again, nothing changes")
        #expect(try JSONDecoder().decode(HistorySync.Payload.self, from: theirs.encoded()) == theirs)
    }

    @Test func aPageDeletedOnOneMacGoesFromTheOther() {
        let before = byURL([page("https://a.example/", now), page("https://b.example/", now, profiles: ["default", "work"])])
        var after = before
        after["https://a.example/"] = nil
        after["https://b.example/"]?.profiles = ["default"]
        var deleted = HistorySync.Deleted()
        deleted.note(before.keys, before: before, after: after, now: later(10), hash: hash)
        let payload = HistorySync.payload(after.values, deleted: deleted, now: later(20))
        #expect(!String(decoding: payload.encoded(), as: UTF8.self).contains("a.example"), "what was deleted is named nowhere")

        let merged = merge(before, .init(), [payload])
        #expect(merged.removed.map(\.url) == ["https://a.example/", "https://b.example/"] && merged.removed.last?.profiles == ["work"])
        #expect(merged.changed.map(\.profiles) == [["default"]])
        // The first Mac reads the second's file from before: nothing comes back.
        let stale = HistorySync.payload(before.values, deleted: .init(), now: later(5))
        let again = merge(after, deleted, [stale])
        #expect(again.changed.isEmpty && again.removed.isEmpty)
        // Visited again after, it does.
        let visited = HistorySync.payload([page("https://a.example/", later(30))], deleted: merged.deleted, now: later(40))
        #expect(merge(after, deleted, [visited]).new.map(\.url) == ["https://a.example/"])
    }

    @Test func browsingDataClearedOnOneMacGoesFromTheOtherOnce() {
        var deleted = HistorySync.Deleted()
        deleted.note(.since(later(-3600)), now: now)
        let theirs = HistorySync.payload([HistoryEntry](), deleted: deleted, now: now)
        let mine = byURL([page("https://recent.example/", later(-60)), page("https://older.example/", later(-7200)), page("https://after.example/", later(60))])
        let merged = merge(mine, .init(), [theirs])
        #expect(merged.removed.map(\.url) == ["https://recent.example/"])
        // An import after brings such a page back here, and the same file doesn't take it out again.
        #expect(merge(mine, merged.deleted, [theirs]).removed.isEmpty)
        for (range, gone) in [(BrowsingDataClear.Range.allTime, 2), (.before(later(-3600)), 1)] {
            var deleted = HistorySync.Deleted()
            deleted.note(range, now: now)
            #expect(merge(mine, .init(), [HistorySync.payload([HistoryEntry](), deleted: deleted, now: now)]).removed.count == gone)
        }
    }

    @Test func aFullHistoryTakesNoPageItWouldTrim() {
        let mine = byURL((0..<3).map { page("https://m\($0).example/", later(Double($0))) })
        let theirs = HistorySync.payload([page("https://older.example/", later(-5)), page("https://newer.example/", later(5))], deleted: .init(), now: now)
        #expect(merge(mine, .init(), [theirs], full: 3).new.map(\.url) == ["https://newer.example/"])
        #expect(merge(mine, .init(), [theirs], full: 4).new.count == 2)
    }

    @Test func onlyWebPagesAndTheNewestAreSent() {
        let many = (0..<(HistorySync.cap + 5)).map { page("https://p\($0).example/", later(-Double($0))) }
        let payload = HistorySync.payload(many, deleted: .init(), now: now)
        #expect(payload.entries.count == HistorySync.cap && payload.entries.first?.url == "https://p0.example/")
        #expect(merge([:], .init(), [HistorySync.Payload(entries: [page("javascript:alert(1)", now)], deleted: .init())]).new.isEmpty)
    }
}

struct LoginSyncTests {
    private func login(_ user: String, _ password: String, site: String = "a.example", profile: String = "Default", at: Date = now) -> LoginSync.Login {
        LoginSync.Login(profile: profile, originURL: "https://\(site)/login", username: user, password: password, signonRealm: "https://\(site)/",
                        created: LoginSync.chromiumTime(at), modified: LoginSync.chromiumTime(at))
    }

    /// A Mac: its store, its state, and a launch that writes what waits.
    private struct Mac {
        var store: [LoginSync.Login] = []
        var state = LoginSync.State()
        var waiting: [LoginSync.Change] = []

        mutating func look(_ others: [LoginSync.Ledger] = [], at: Date) {
            (state, waiting) = LoginSync.sync(state, stores: ["Default": .init(logins: store)], waiting: waiting, others: others, now: at)
        }

        mutating func launch() {
            for change in waiting {
                store.removeAll { $0.key == change.key }
                if var login = change.login {
                    login.modified = change.at
                    store.append(login)
                }
            }
            waiting = []
        }

        var passwords: [String: String] { Dictionary(uniqueKeysWithValues: store.map { ($0.username, $0.password) }) }
    }

    @Test func passwordsChangesAndDeletionsReachTheOtherMac() {
        var a = Mac(store: [login("ann", "one")]), b = Mac(store: [login("bob", "two")])
        a.look(at: now)
        b.look([a.state.ledger], at: now)
        a.look([b.state.ledger], at: now)
        #expect(a.waiting.map(\.username) == ["bob"] && b.waiting.map(\.username) == ["ann"], "written at the next launch")
        // Looks until then don't take what waits for deleted here.
        for t in 1...3 { a.look([b.state.ledger], at: later(Double(t))); b.look([a.state.ledger], at: later(Double(t))) }
        #expect(a.waiting.count == 1 && a.state.ledger.live.count == 2)
        a.launch(); b.launch()
        a.look([b.state.ledger], at: later(10)); b.look([a.state.ledger], at: later(10))
        #expect(a.passwords == ["ann": "one", "bob": "two"] && b.passwords == a.passwords)
        #expect(a.waiting.isEmpty && b.waiting.isEmpty && a.state.ledger.encoded() == b.state.ledger.encoded(), "both settle")

        a.store = [login("ann", "new", at: later(20)), login("bob", "two")]
        a.look([b.state.ledger], at: later(21)); b.look([a.state.ledger], at: later(22)); b.launch()
        #expect(b.passwords["ann"] == "new")
        b.store.removeAll { $0.username == "bob" }
        b.look([a.state.ledger], at: later(30)); a.look([b.state.ledger], at: later(31))
        #expect(a.waiting.map(\.username) == ["bob"] && a.waiting[0].login == nil)
        a.launch()
        a.look([b.state.ledger], at: later(32))
        #expect(a.passwords == ["ann": "new"] && a.waiting.isEmpty)
    }

    @Test func aPasswordChangedHereWhileOneWaitsWinsIfItIsLater() {
        var a = Mac(store: [login("ann", "one")]), b = Mac(store: [login("ann", "two", at: later(10))])
        b.look(at: later(11))
        a.look([b.state.ledger], at: later(12))
        #expect(a.waiting.count == 1)
        a.store = [login("ann", "three", at: later(20))]
        a.look([b.state.ledger], at: later(21))
        #expect(a.waiting.isEmpty && a.state.ledger.entries.values.first?.value?.password == "three")
        b.look([a.state.ledger], at: later(22))
        #expect(b.waiting.first?.login?.password == "three")
    }

    @Test func whatCantBeReadIsNeverDeletedElsewhere() {
        var a = Mac(store: (0..<4).map { login("u\($0)", "p") })
        a.look(at: now)
        let before = a.state
        // No store read at all (the file was busy, or the Keychain said no).
        #expect(LoginSync.sync(before, stores: [:], waiting: [], others: [], now: later(5)).state == before)
        // One row that doesn't decrypt.
        let key = login("u0", "p").key
        let partly = LoginSync.sync(before, stores: ["Default": .init(logins: Array(a.store.dropFirst()), unreadable: [key])], waiting: [], others: [], now: later(5))
        #expect(partly.state == before)
        // Every password gone at once: Chromium made its store anew.
        let emptied = LoginSync.sync(before, stores: ["Default": .init(logins: [])], waiting: [], others: [], now: later(5))
        #expect(emptied.state.ledger == before.ledger && emptied.state.absent.count == 4)
        // One deleted by hand is.
        a.store.removeFirst()
        a.look(at: later(5))
        #expect(a.state.ledger.live.count == 3)
    }

    @Test func aFileCantNameAnotherPlaceOrAnotherSite() {
        let other = login("ann", "x", profile: "../../elsewhere")
        var ledger = LoginSync.Ledger()
        ledger.note([other.key: other, login("bob", "x").key: login("eve", "x")], now: now)
        let made = LoginSync.sync(.init(), stores: [:], waiting: [], others: [ledger], now: later(1))
        #expect(made.waiting.isEmpty && made.state.ledger.entries.isEmpty)
        #expect(LoginSync.isProfileFolder("Default") && LoginSync.isProfileFolder("Profile \(UUID().uuidString)"))
        for name in ["", "Profile ../x", "Container \(UUID().uuidString)", "Profile 1", ".."] { #expect(!LoginSync.isProfileFolder(name)) }
    }

    @Test func chromiumTimesConvertBack() {
        let time: Int64 = 13_444_473_600_123_456
        #expect(abs(LoginSync.chromiumTime(LoginSync.date(time)) - time) <= 2)
    }
}

struct ProfileSyncNoteWithHistoryTests {
    @Test func saysSoWhenPasswordsAndHistorySyncToo() {
        let line = ProfileSyncNote.plain(syncOn: true, withHistory: true)
        #expect(line == "Profiles *sync* to your other Macs, but you sign in to websites on each one.")
        #expect(ProfileSyncNote.plain(syncOn: false, withHistory: true) == ProfileSyncNote.plain(syncOn: false))
    }
}

struct SyncCodeTests {
    private func check(_ bytes: [UInt8]) -> [UInt8] { [bytes.reduce(7) { $0 &* 31 &+ $1 }] }

    @Test func aCodeReadsBackAsItIsTyped() {
        for seed in 0..<50 {
            let bytes = (0..<SyncCode.byteCount).map { UInt8(truncatingIfNeeded: $0 * 37 + seed * 11) }
            let text = SyncCode.text(bytes, check: check)
            #expect(text.count == 34 && text.split(separator: "-").allSatisfy { $0.count == 4 })
            #expect(SyncCode.bytes(text, check: check) == bytes)
            #expect(SyncCode.bytes(" " + text.lowercased().replacingOccurrences(of: "-", with: " ") + "\n", check: check) == bytes)
            #expect(SyncCode.bytes(text.replacingOccurrences(of: "0", with: "O").replacingOccurrences(of: "1", with: "l"), check: check) == bytes)
        }
    }

    @Test func aSlipIsCaught() {
        let bytes = (0..<SyncCode.byteCount).map { UInt8($0 * 9) }
        let text = SyncCode.text(bytes, check: check)
        for bad in ["", "1234", String(text.dropLast()), text + "0", text.replacingOccurrences(of: text.prefix(4), with: "UUUU")] {
            #expect(SyncCode.bytes(bad, check: check) == nil, "\(bad)")
        }
        var characters = Array(text)
        characters[0] = characters[0] == "7" ? "8" : "7"
        #expect(SyncCode.bytes(String(characters), check: check) == nil)
    }
}
