import Foundation
import Testing
@testable import CraCore

/// Snooze (not in Arc: SigmaOS's snoozed tabs): when a tab comes back, which tabs can go, and what stays snoozed.
struct TabSnoozeTests {
    private static let us = calendar("en_US")

    private static func calendar(_ locale: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: locale)
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return c
    }

    /// December 2026: the 21st is a Monday.
    private static func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        us.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private static func offered(_ now: Date, _ calendar: Calendar = us) -> [SnoozeChoice: Date] {
        Dictionary(uniqueKeysWithValues: SnoozeChoice.offered(now: now, calendar: calendar).map { ($0.choice, $0.date) })
    }

    @Test func aWeekdayMorningOffersTheWholeWeek() {
        let now = Self.date(22, 10, 20)
        #expect(Self.offered(now) == [.hour: Self.date(22, 11, 20), .evening: Self.date(22, 18), .tomorrow: Self.date(23, 9),
                                      .weekend: Self.date(26, 9), .nextWeek: Self.date(28, 9)])
        let dates = SnoozeChoice.offered(now: now, calendar: Self.us).map(\.date)
        #expect(dates == dates.sorted(), "soonest first")
    }

    @Test func thisEveningGoesOnceItIsAnHourAway() {
        #expect(Self.offered(Self.date(22, 16, 59))[.evening] == Self.date(22, 18))
        #expect(Self.offered(Self.date(22, 17))[.evening] == nil)
        #expect(Self.offered(Self.date(22, 23))[.evening] == nil)
    }

    @Test func upInTheNightThisMorningIsTheComingOne() {
        #expect(Self.offered(Self.date(22, 1))[.morning] == Self.date(22, 9))
        #expect(Self.offered(Self.date(22, 1))[.tomorrow] == Self.date(23, 9))
        #expect(Self.offered(Self.date(22, 5))[.morning] == nil)
    }

    /// No two rows bring the tab back at one time.
    @Test func theWeekendAndNextWeekAreNeverTomorrowTwice() {
        let friday = Self.offered(Self.date(25, 12))
        #expect(friday[.weekend] == nil && friday[.nextWeek] == Self.date(28, 9))
        let saturday = Self.offered(Self.date(26, 12))
        #expect(saturday[.weekend] == nil && saturday[.nextWeek] == Self.date(28, 9))
        let sunday = Self.offered(Self.date(27, 12))
        #expect(sunday[.weekend] == nil && sunday[.nextWeek] == nil && sunday[.tomorrow] == Self.date(28, 9))
    }

    @Test func rowsSayWhenTheTabComesBack() {
        let us = Locale(identifier: "en_US")
        func title(_ c: SnoozeChoice, _ d: Date) -> String { c.title(d, calendar: Self.us, locale: us).replacingOccurrences(of: "\u{202F}", with: " ") }
        #expect(title(.tomorrow, Self.date(23, 9)) == "Tomorrow, 9:00 AM")
        #expect(title(.evening, Self.date(22, 18)) == "This Evening, 6:00 PM")
        #expect(title(.nextWeek, Self.date(28, 9)) == "Next Week, Mon 9:00 AM")
        func until(_ d: Date) -> String {
            SnoozeTime.until(d, now: Self.date(22, 10), calendar: Self.us, locale: us).replacingOccurrences(of: "\u{202F}", with: " ")
        }
        #expect(until(Self.date(22, 18)) == "Snoozed until 6:00 PM")
        #expect(until(Self.date(23, 9)) == "Snoozed until Wed 9:00 AM", "another day says which")
    }

    @Test func tabsComeDueInOrderAndOnlyArchivedOnesStaySnoozed() throws {
        let a = UUID(), b = UUID(), c = UUID()
        var tabs = SnoozedTabs()
        #expect(tabs.isEmpty)
        tabs.snooze(a, until: Self.date(23, 9))
        tabs.snooze(b, until: Self.date(22, 18))
        tabs.snooze(c, until: Self.date(28, 9))
        #expect(tabs.due(now: Self.date(22, 17)) == [])
        #expect(tabs.due(now: Self.date(23, 9)) == [b, a], "at its time a tab is due, the last one due last")
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(SnoozedTabs.self, from: encoder.encode(tabs)) == tabs)
        tabs.keep(archived: [a, c])
        #expect(tabs.ids == [a, c] && tabs.date(b) == nil, "one restored early is done")
        tabs.remove(a)
        #expect(tabs.ids == [c])
    }

    @Test func onlyAPageInTodayCanBeSnoozed() {
        #expect(SnoozedTabs.canSnooze(pinned: false, empty: false, incognito: false, liveItem: false))
        #expect(!SnoozedTabs.canSnooze(pinned: true, empty: false, incognito: false, liveItem: false))
        #expect(!SnoozedTabs.canSnooze(pinned: false, empty: true, incognito: false, liveItem: false))
        #expect(!SnoozedTabs.canSnooze(pinned: false, empty: false, incognito: true, liveItem: false))
        #expect(!SnoozedTabs.canSnooze(pinned: false, empty: false, incognito: false, liveItem: true))
    }

    @Test func theToastNamesOneTabAndCountsSeveral() {
        #expect(SnoozedTabs.backText(titles: ["Flights"]) == "Back from snooze: Flights")
        #expect(SnoozedTabs.backText(titles: ["Flights", "Rent"]) == "2 snoozed tabs are back")
    }
}
