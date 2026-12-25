import CoreGraphics
import Foundation
import Testing
@testable import CraCore

/// Text shared from another app's share sheet, to Browse for Me (Arc Search 1.16).
struct MobileSharedQuestionTests {
    @Test func sharedTextIsAQuestionAndASharedLinkStaysALink() {
        #expect(MobileShareInbox.shared(url: "https://a.example/", text: "A page") == .link("https://a.example/"))
        #expect(MobileShareInbox.shared(url: nil, text: "  why is\nthe sky blue ") == .question("why is the sky blue"))
        #expect(MobileShareInbox.shared(url: nil, text: "https://a.example/x") == .link("https://a.example/x"),
                "some apps share a link as text")
        #expect(MobileShareInbox.shared(url: nil, text: "see https://a.example/x") == .question("see https://a.example/x"))
        #expect(MobileShareInbox.shared(url: "file:///tmp/a", text: nil) == nil)
        #expect(MobileShareInbox.shared(url: nil, text: " \n ") == nil)
        #expect(MobileShareInbox.shared(url: nil, text: nil) == nil)
    }

    @Test func theAppTakesTheLastQuestionOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let asked = MobileShareInbox.update(in: folder) { (inbox: inout MobileShareInbox) in inbox.ask("first") && inbox.ask(" second one ") }
        #expect(asked == true)
        #expect(MobileShareInbox.hasLinks(in: folder), "a question alone is something to take")
        let question = MobileShareInbox.update(in: folder) { (inbox: inout MobileShareInbox) in inbox.takeQuestion() } ?? nil
        #expect(question == "second one")
        #expect(!MobileShareInbox.hasLinks(in: folder))
    }

    @Test func aQuestionLeavesTheLinksAndThePlaceAlone() {
        var inbox = MobileShareInbox()
        inbox.save(url: "https://a.example/", title: "A", to: .favorites, at: Date(timeIntervalSince1970: 0))
        let blank = inbox.ask("  ")
        #expect(!blank)
        #expect(inbox.question == nil)
        let long = inbox.ask(String(repeating: "word ", count: 100))
        #expect(long)
        #expect((inbox.question ?? "").count <= 200)
        #expect(inbox.items.count == 1 && inbox.lastPlace == .phone(.favorites))
        let taken = [inbox.takeQuestion(), inbox.takeQuestion()]
        #expect(taken[0] != nil && taken[1] == nil && inbox.items.count == 1)
    }
}

struct MobileTranslateOfferTests {
    private func answer(_ language: String, confidence: Double = 0.99, letters: Int = 900, target: String = "en",
                        preferred: [String] = ["en-US"], settings: MobileSettings = MobileSettings(), declined: Bool = false) -> MobileTranslateOffer.Answer {
        MobileTranslateOffer.answer(for: .init(language: language, confidence: confidence, letters: letters), target: target,
                                    preferred: preferred, settings: settings, declined: declined)
    }

    @Test func aPageInALanguageThePhoneIsntSetToIsOffered() {
        #expect(answer("fr") == .offer("fr"))
        #expect(answer("zh-Hans") == .offer("zh"))
        #expect(answer("en") == .nothing, "the phone's language")
        #expect(answer("fr", preferred: ["en-US", "fr-CA"]) == .nothing, "its owner reads French too")
        #expect(answer("de", target: "de", preferred: ["en-US"]) == .nothing, "already what Translate writes")
        #expect(answer("nn", preferred: ["nb-NO"]) == .nothing)
        #expect(answer("und") == .nothing)
        #expect(MobileTranslateOffer.answer(for: nil, target: "en", preferred: [], settings: MobileSettings(), declined: false) == .nothing)
    }

    @Test func aGuessOrAFewWordsIsNotOffered() {
        #expect(answer("fr", confidence: 0.6) == .nothing)
        #expect(answer("fr", letters: 119) == .nothing)
        #expect(answer("fr", confidence: 0.85, letters: 120) == .offer("fr"))
        #expect(MobileTranslateOffer.letters(in: "Été 2026 – 夏!") == 4)
    }

    @Test func alwaysNeverAndOffAreKept() {
        var settings = MobileSettings()
        settings.alwaysTranslate("fr-CA")
        #expect(answer("fr", settings: settings) == .translate("fr"))
        #expect(answer("fr", settings: settings, declined: true) == .translate("fr"), "always is always")
        #expect(answer("fr", preferred: ["fr"], settings: settings) == .nothing, "a language the phone has since been set to")
        settings.neverTranslate("fr")
        #expect(settings.alwaysTranslates.isEmpty && settings.neverTranslates == ["fr"])
        #expect(answer("fr", settings: settings) == .nothing)
        #expect(answer("de", settings: settings) == .offer("de"))
        settings.alwaysTranslate("fr")
        settings.alwaysTranslate("fr")
        #expect(settings.alwaysTranslates == ["fr"] && settings.neverTranslates.isEmpty)
        settings.offersTranslation = false
        #expect(answer("fr", settings: settings) == .nothing && answer("de", settings: settings) == .nothing)
    }

    @Test func aClosedOfferStaysAwayOnItsSite() {
        #expect(answer("fr", declined: true) == .nothing)
    }

    @Test func theSettingsAreInTheFileAndAnOlderOneHasTheDefaults() throws {
        var settings = MobileSettings()
        settings.offersTranslation = false
        settings.showsLinkPreviews = false
        settings.alwaysTranslate("fr")
        settings.neverTranslate("de")
        #expect(try JSONDecoder().decode(MobileSettings.self, from: JSONEncoder().encode(settings)) == settings)
        let old = try JSONDecoder().decode(MobileSettings.self, from: Data("{}".utf8))
        #expect(old.offersTranslation && old.showsLinkPreviews && old.alwaysTranslates.isEmpty && old.neverTranslates.isEmpty)
    }
}

struct MobileLinkPreviewTests {
    @Test func onlyAWebPageIsLoadedForAPreview() {
        #expect(MobileLinkMenu.previews(address: "https://a.example/x", enabled: true))
        #expect(MobileLinkMenu.previews(address: "HTTP://a.example", enabled: true))
        #expect(!MobileLinkMenu.previews(address: "https://a.example/x", enabled: false))
        #expect(!MobileLinkMenu.previews(address: "https://a.example/x.zip", enabled: true, isDownload: true))
        for address in ["mailto:a@example.com", "data:text/html,hi", "javascript:void(0)", "https://", "tel:123"] {
            #expect(!MobileLinkMenu.previews(address: address, enabled: true), "\(address)")
        }
    }

    @Test func aPreviewNeverLeavesForAnotherApp() {
        #expect(MobileLinkMenu.previewLoads("https://a.example/") && MobileLinkMenu.previewLoads("about:blank"))
        for address in ["itms-apps://x", "tel:123", "someapp://open", "mailto:a@example.com"] {
            #expect(!MobileLinkMenu.previewLoads(address), "\(address)")
        }
    }

    @Test func thePreviewGivesWayToTheRows() {
        let phone = CGRect(x: 0, y: 62, width: 402, height: 778)
        #expect(MobileLinkMenu.previewHeight(menuHeight: 330, safe: phone) == MobileLinkMenu.previewHeight)
        #expect(MobileLinkMenu.previewHeight(menuHeight: 330, safe: CGRect(x: 0, y: 0, width: 402, height: 474)) == 110)
        #expect(MobileLinkMenu.previewHeight(menuHeight: 330, safe: CGRect(x: 60, y: 0, width: 750, height: 380)) == 0, "on its side")
    }
}

struct MobileCalendarFileTests {
    private let copenhagen = TimeZone(identifier: "Europe/Copenhagen")!

    private func file(_ lines: String, header: String = "BEGIN:VCALENDAR\nVERSION:2.0") -> Data {
        Data("\(header)\nBEGIN:VEVENT\n\(lines)\nEND:VEVENT\nEND:VCALENDAR\n".replacingOccurrences(of: "\n", with: "\r\n").utf8)
    }

    private func event(_ lines: String) -> MobileCalendarFile.Event? {
        guard case .editor(let event) = MobileCalendarFile.offer(for: file(lines), floating: copenhagen) else { return nil }
        return event
    }

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    @Test func anInvitationIsReadWhole() {
        let read = event("""
        UID:1@example.com
        SUMMARY:Dinner\\, then a film
        DTSTART;TZID=America/New_York:20270110T190000
        DTEND;TZID="America/New_York":20270110T213000
        LOCATION:12 Main St\\; upstairs
        DESCRIPTION:Bring\\na coat and a
          friend
        URL:https://example.com/e/1
        BEGIN:VALARM
        ACTION:DISPLAY
        TRIGGER:-PT15M
        DESCRIPTION:Not the event's
        END:VALARM
        BEGIN:VALARM
        TRIGGER;RELATED=END:PT5M
        END:VALARM
        """)
        #expect(read == .init(title: "Dinner, then a film", start: date("2027-01-11T00:00:00Z"), end: date("2027-01-11T02:30:00Z"),
                               timeZone: "America/New_York", location: "12 Main St; upstairs", notes: "Bring\na coat and a friend",
                               url: "https://example.com/e/1", alarms: [-900]))
    }

    @Test func timesAreInTheZoneTheyName() {
        #expect(event("DTSTART:20270701T100000Z")?.start == date("2027-07-01T10:00:00Z"))
        #expect(event("DTSTART:20270701T100000")?.start == date("2027-07-01T08:00:00Z"), "a floating time is the phone's")
        #expect(event("DTSTART;TZID=Romance Standard Time:20270701T100000")?.start == date("2027-07-01T08:00:00Z"), "Outlook's names")
        #expect(event("DTSTART;TZID=/citadel.org/20250101_1/Europe/Berlin:20270701T100000")?.start == date("2027-07-01T08:00:00Z"))
        #expect(event("DTSTART;TZID=Somewhere Standard Time:20270701T100000") == nil, "never at a guessed time")
        #expect(event("DTSTART;TZID=EST:20270701T100000") == nil)
        for bad in ["20270230", "20271301", "2027", "20270701T250000", "tomorrow", "20270701T1000Q0"] {
            #expect(event("DTSTART:\(bad)") == nil, "\(bad)")
        }
    }

    /// The file's all-day end is the day after the last; EventKit's is the last.
    @Test func allDayEventsEndOnTheirLastDay() {
        let three = event("DTSTART;VALUE=DATE:20270701\nDTEND;VALUE=DATE:20270704")
        #expect(three?.isAllDay == true && three?.timeZone == nil)
        #expect(three?.start == date("2027-06-30T22:00:00Z") && three?.end == date("2027-07-02T22:00:00Z"))
        let one = event("DTSTART;VALUE=DATE:20270701")
        #expect(one != nil && one?.start == one?.end)
        #expect(event("DTSTART;VALUE=DATE:20270701\nDTEND:20270701T100000Z") == nil)
    }

    @Test func aLengthStandsInForAnEnd() {
        #expect(event("DTSTART:20270701T100000Z\nDURATION:PT1H30M")?.end == date("2027-07-01T11:30:00Z"))
        // A day over the clock change is a calendar day: 23 hours.
        #expect(event("DTSTART:20270327T120000\nDURATION:P1D")?.end == date("2027-03-28T10:00:00Z"))
        #expect(event("DTSTART:20270701T100000Z\nDURATION:-PT1H") == nil)
        #expect(event("DTSTART:20270701T100000Z\nDURATION:P1H") == nil)
        #expect(event("DTSTART:20270701T100000Z\nDTEND:20270701T090000Z") == nil)
    }

    @Test func repeatRulesTheCalendarTakesAreKept() {
        func rule(_ text: String) -> MobileCalendarFile.Recurrence? { event("DTSTART:20270701T100000Z\nRRULE:\(text)")?.recurrence }
        let biweekly = rule("FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH;COUNT=10;WKST=MO")
        #expect(biweekly?.frequency == .weekly && biweekly?.interval == 2 && biweekly?.end == .count(10))
        #expect(biweekly?.days == [.init(weekday: 3), .init(weekday: 5)])
        #expect(rule("FREQ=MONTHLY;BYDAY=-1FR")?.days == [.init(weekday: 6, ordinal: -1)])
        #expect(rule("FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1")?.positions == [-1])
        #expect(rule("FREQ=MONTHLY;BYMONTHDAY=1,15")?.monthDays == [1, 15])
        #expect(rule("FREQ=YEARLY;BYMONTH=7;BYMONTHDAY=1")?.months == [7])
        #expect(rule("FREQ=DAILY;UNTIL=20270801T100000Z")?.end == .until(date("2027-08-01T10:00:00Z")))
        #expect(rule("FREQ=WEEKLY;UNTIL=20270801")?.end == .until(date("2027-08-01T23:59:59Z")), "the last day whole")
        #expect(rule("FREQ=DAILY;BYDAY=MO,WE")?.frequency == .weekly)
    }

    /// An event the calendar would get wrong isn't offered at all.
    @Test func whatTheCalendarCantBeToldIsNotOffered() {
        for rule in ["FREQ=HOURLY", "FREQ=YEARLY;BYWEEKNO=20", "FREQ=YEARLY;BYMONTHDAY=9", "FREQ=WEEKLY;BYDAY=2TU", "COUNT=3",
                     "FREQ=DAILY;INTERVAL=2;BYDAY=MO", "FREQ=WEEKLY;INTERVAL=2;BYDAY=SU,MO;WKST=SU", "FREQ=DAILY;COUNT=2;UNTIL=20270801",
                     "FREQ=DAILY;INTERVAL=0", "FREQ=MONTHLY;BYSETPOS=1", "FREQ=WEEKLY;BYDAY="] {
            #expect(event("DTSTART:20270701T100000Z\nRRULE:\(rule)") == nil, "\(rule)")
        }
        #expect(event("DTSTART:20270701T100000Z\nRRULE:FREQ=DAILY\nEXDATE:20270702T100000Z") == nil)
        #expect(event("DTSTART:20270701T100000Z\nRECURRENCE-ID:20270702T100000Z") == nil)
        #expect(event("SUMMARY:No start") == nil)
    }

    @Test func severalEventsAreOfferedTogetherAndCancelledOnesLeftOut() {
        let one = "BEGIN:VEVENT\nDTSTART:20270701T100000Z\nSUMMARY:One\nEND:VEVENT\n"
        let gone = "BEGIN:VEVENT\nDTSTART:20270701T100000Z\nSUMMARY:Gone\nSTATUS:CANCELLED\nEND:VEVENT\n"
        let two = "BEGIN:VEVENT\nDTSTART:20270702T100000Z\nEND:VEVENT\n"
        // The zone's own rules carry a DTSTART and an RRULE that aren't an event's.
        let zone = "BEGIN:VTIMEZONE\nTZID:X\nBEGIN:STANDARD\nDTSTART:19701025T030000\nRRULE:FREQ=YEARLY;BYDAY=-1SU;BYMONTH=10\nEND:STANDARD\nEND:VTIMEZONE\n"
        func offer(_ body: String) -> MobileCalendarFile.Offer? {
            MobileCalendarFile.offer(for: Data("BEGIN:VCALENDAR\n\(zone)\(body)END:VCALENDAR".utf8), floating: copenhagen)
        }
        guard case .addAll(let events) = offer(one + gone + two) else { Issue.record("not offered"); return }
        #expect(events.map(\.title) == ["One", "New Event"])
        #expect(MobileCalendarFile.question(count: 2) == "Add 2 events to your calendar?")
        #expect(MobileCalendarFile.addedNote(count: 1) == "Added 1 event")
        #expect(MobileCalendarFile.summary(of: events) == "One\nNew Event")
        #expect(MobileCalendarFile.summary(of: events, limit: 1) == "One\n…")
        guard case .editor(let only) = offer(one + gone) else { Issue.record("one is left"); return }
        #expect(only.title == "One")
        #expect(offer(gone) == nil && offer("") == nil)
        #expect(offer(String(repeating: one, count: MobileCalendarFile.mostEvents + 1)) == nil)
    }

    @Test func aFoldedLineAndABrokenFile() {
        // Folded inside the two bytes of "é".
        var folded = Data("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20270701T100000Z\r\nSUMMARY:Caf".utf8)
        folded += [0xC3, 0x0D, 0x0A, 0x20, 0xA9]
        folded += Data("\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n".utf8)
        guard case .editor(let event) = MobileCalendarFile.offer(for: folded, floating: copenhagen) else { Issue.record("not read"); return }
        #expect(event.title == "Café")
        #expect(MobileCalendarFile.offer(for: folded.dropLast(20), floating: copenhagen) == nil, "cut short")
        #expect(MobileCalendarFile.offer(for: Data("<html>Sign in</html>".utf8), floating: copenhagen) == nil)
        #expect(MobileCalendarFile.offer(for: Data(), floating: copenhagen) == nil)
    }

    @Test func aCalendarFileFromThePageOnScreenIsOffered() {
        #expect(MobileDownloads.opening(forName: "Invite.ICS") == .calendar)
        #expect(MobileDownloads.arrival(forName: "invite.ics", bytes: 900, onScreen: true) == .offerToCalendar)
        #expect(MobileDownloads.arrival(forName: "invite.ics", bytes: 900, onScreen: false) == .announce)
        #expect(MobileDownloads.arrival(forName: "invite.ics", bytes: MobileCalendarFile.largestFile + 1, onScreen: true) == .announce)
        #expect(MobileDownloads.fileName(suggested: "event", mimeType: "text/calendar") == "event.ics")
        #expect(MobileDownloads.fileName(suggested: "event.ics", mimeType: "text/calendar") == "event.ics")
        #expect(MobileDownloads.fileName(suggested: "event.php", mimeType: "Text/Calendar") == "event.php.ics")
    }

    // MARK: Translated words and the page they are from

    @Test func translatedWordsStayOffAPageOpenedMeanwhile() {
        let first = URL(string: "https://example.fr/un"), second = URL(string: "https://example.fr/deux")
        #expect(MobileTranslate.belongs(collectedAt: first, nowAt: first))
        #expect(!MobileTranslate.belongs(collectedAt: first, nowAt: second))
        #expect(!MobileTranslate.belongs(collectedAt: first, nowAt: nil))
        #expect(!MobileTranslate.belongs(collectedAt: nil, nowAt: nil))
    }

    /// Loaded again at the same address: nothing was written, so it isn't called translated.
    @Test func aPageLoadedAgainIsNotCalledTranslated() {
        #expect(MobileTranslate.wrote(3))
        #expect(!MobileTranslate.wrote(0))
        #expect(!MobileTranslate.wrote(nil))
    }
}
