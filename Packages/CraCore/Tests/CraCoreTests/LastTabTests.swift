import CraCore
import Foundation
import Testing

/// "Continue from your iPhone?": the page each device leaves for the others, and when one is asked about.
struct LastTabTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func tab(_ url: String = "https://example.com/story", ago: TimeInterval = 60, on device: LastTab.Device = .phone,
             title: String = "A Story") throws -> LastTab {
        try #require(LastTab(address: url, title: title, device: device, offTheRecord: false, usedAt: now.addingTimeInterval(-ago)))
    }

    // MARK: The file

    @Test func onlyWebPagesOutsideIncognitoAreLeft() throws {
        #expect(LastTab(address: "https://example.com/", title: "", device: .mac, offTheRecord: true, usedAt: now) == nil, "incognito")
        for address in ["", "cra://settings", "file:///etc/hosts", "data:text/html,x"] {
            #expect(LastTab(address: address, title: "", device: .mac, offTheRecord: false, usedAt: now) == nil, "\(address)")
        }
        #expect(try tab(title: " ").title == "example.com", "no title: the site")
    }

    @Test func theFileRoundTripsAndHoldsNoPageOnceTurnedOff() throws {
        let left = try tab()
        #expect(LastTab(file: try #require(left.file)) == left)
        let off = try #require(LastTab.nothing(device: .phone, at: now).file)
        #expect(LastTab(file: off) == nil && !String(decoding: off, as: UTF8.self).contains("http"))
    }

    @Test func filesItCannotTrustAreIgnored() {
        func file(version: Int = 1, url: String = "https://a.example/", device: String = "mac") -> Data {
            Data(#"{"version":\#(version),"url":"\#(url)","title":"A","device":"\#(device)","usedAt":"2027-01-15T08:00:00Z"}"#.utf8)
        }
        #expect(LastTab(file: file()) != nil)
        #expect(LastTab(file: file(version: 2)) == nil, "a newer Cra's")
        #expect(LastTab(file: file(url: "file:///etc/hosts")) == nil)
        #expect(LastTab(file: file(url: "cra://action/quit")) == nil)
        #expect(LastTab(file: file(device: "watch")) == nil)
        #expect(LastTab(file: Data("{".utf8)) == nil)
    }

    @Test func theOthersFilesAreFoundWithoutThisDevicesOwn() {
        let names = ["last-tab-ME.json", "last-tab-A1.json", ".last-tab-B-2.json.icloud", "last-tab-A1.json", "sidebar.json",
                     "last-tab-.json", "last-tab-a b.json", "phone-pins-A1.json", "last-tab-A1 2.json"]
        #expect(LastTab.others(in: names, own: "ME") == ["last-tab-A1.json", "last-tab-B-2.json"])
        #expect(LastTab.isFileName(LastTab.fileName(device: UUID().uuidString)))
        #expect(!LastTab.isFileName("last-tab-../x.json"))
    }

    // MARK: The question

    @Test func aPageJustUsedElsewhereIsAskedAboutOnce() throws {
        var question = ContinueTabQuestion()
        let left = try tab()
        #expect(question.ask([left], showing: nil, now: now) == left)
        #expect(question.ask([left], showing: nil, now: now.addingTimeInterval(3)) == nil, "asked already")
        let later = now.addingTimeInterval(ContinueTabQuestion.restsAfterAsking + 1)
        let again = try #require(LastTab(address: left.url, title: "", device: .phone, offTheRecord: false, usedAt: later))
        #expect(question.ask([again], showing: nil, now: later) == again, "used again much later")
    }

    @Test func anOldPageOrTheOneInFrontIsNotAskedAbout() throws {
        var question = ContinueTabQuestion()
        #expect(question.ask([], showing: nil, now: now) == nil)
        #expect(question.ask([try tab(ago: ContinueTabQuestion.recent + 1)], showing: nil, now: now) == nil, "too long ago")
        #expect(question.ask([try tab(ago: -3600)], showing: nil, now: now) == nil, "a clock far ahead")
        #expect(question.ask([try tab()], showing: "https://example.com/story", now: now) == nil, "in front already")
        #expect(question.ask([try tab(ago: -5)], showing: nil, now: now) != nil, "a clock slightly ahead")
    }

    /// Switching apps on one device never asks: the other one wasn't used in between.
    @Test func onlyAPageUsedSinceThisDeviceWasLeftIsAskedAbout() throws {
        var question = ContinueTabQuestion()
        question.left(at: now.addingTimeInterval(-30))
        #expect(question.ask([try tab(ago: 60)], showing: nil, now: now) == nil)
        #expect(question.ask([try tab(ago: 10)], showing: nil, now: now) != nil)
    }

    /// The page used last is the one meant, so an older one is never offered in its place.
    @Test func theDeviceUsedLastWins() throws {
        var question = ContinueTabQuestion()
        let phone = try tab("https://a.example/", ago: 90), pad = try tab("https://b.example/", ago: 20, on: .pad)
        #expect(question.ask([pad, phone], showing: "https://b.example/", now: now) == nil)
        #expect(question.ask([phone, pad], showing: nil, now: now) == pad)
    }

    @Test func theQuestionNamesTheDevice() throws {
        #expect(try tab(on: .mac).question == "Continue from your Mac?")
        #expect(try tab(on: .phone).question == "Continue from your iPhone?")
        #expect(try tab(on: .pad).question == "Continue from your iPad?")
        #expect(try tab().sentence == "Continue with “A Story” from your iPhone?")
        let long = String(repeating: "a", count: 60), cut = String(repeating: "a", count: 39) + "…"
        #expect(try tab(on: .pad, title: long).sentence == "Continue with “\(cut)” from your iPad?", "one line")
    }

    /// On until turned off, and kept, on both apps; an older file has no key.
    @Test func theSwitchIsOnUntilTurnedOff() throws {
        #expect(SyncState().asksToContinue && MobileSettings().asksToContinue)
        var mac = try JSONDecoder().decode(SyncState.self, from: Data(#"{"devices":[]}"#.utf8))
        #expect(mac.asksToContinue)
        mac.asksToContinue = false
        #expect(try !JSONDecoder().decode(SyncState.self, from: JSONEncoder().encode(mac)).asksToContinue)
        var phone = try JSONDecoder().decode(MobileSettings.self, from: Data("{}".utf8))
        #expect(phone.asksToContinue)
        phone.asksToContinue = false
        #expect(try !JSONDecoder().decode(MobileSettings.self, from: JSONEncoder().encode(phone)).asksToContinue)
    }
}
