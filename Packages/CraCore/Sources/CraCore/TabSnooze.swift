import Foundation

/// Snooze (not in Arc: SigmaOS's snoozed tabs): a Today tab leaves the sidebar until a time picked in its right-click
/// menu, then comes back by itself at the top of its space's Today, unread. While it is away it is an ordinary tab in the
/// Archive, so ⌘Z, ⇧⌘T and Library ▸ Archived Tabs bring it back early as they do any closed tab, and that ends the snooze.
public enum SnoozeChoice: String, CaseIterable, Sendable {
    case hour, morning, evening, tomorrow, weekend, nextWeek

    /// The hours a day starts and an evening does.
    public static let morningHour = 9
    public static let eveningHour = 18
    /// Up before this hour, the night isn't over: the next morning is "This Morning".
    static let nightEnds = 5

    /// When the tab comes back, or nil when the choice makes no sense now (This Evening late in the day).
    public func date(from now: Date, calendar: Calendar = .current) -> Date? {
        let hour = calendar.component(.hour, from: now)
        func at(_ hour: Int, on day: Date) -> Date? { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) }
        func after(days: Int) -> Date? { calendar.date(byAdding: .day, value: days, to: now).flatMap { at(Self.morningHour, on: $0) } }
        switch self {
        case .hour:
            return now.addingTimeInterval(3600)
        case .morning:
            return hour < Self.nightEnds ? at(Self.morningHour, on: now) : nil
        case .evening:
            // Not within an hour of it: In 1 Hour is that.
            return hour < Self.eveningHour - 1 ? at(Self.eveningHour, on: now) : nil
        case .tomorrow:
            return after(days: 1)
        case .weekend:
            // The Mac's own weekend (Friday and Saturday in some regions). On it, or the day before it (Tomorrow), no row.
            guard !calendar.isDateInWeekend(now), let day = calendar.nextWeekend(startingAfter: now)?.start,
                  let date = at(Self.morningHour, on: day), date != SnoozeChoice.tomorrow.date(from: now, calendar: calendar) else { return nil }
            return date
        case .nextWeek:
            // The first day after the weekend; on the weekend's last day that is Tomorrow.
            let weekend = calendar.dateIntervalOfWeekend(containing: now) ?? calendar.nextWeekend(startingAfter: now)
            guard let day = weekend?.end, let date = at(Self.morningHour, on: day),
                  date != SnoozeChoice.tomorrow.date(from: now, calendar: calendar) else { return nil }
            return date
        }
    }

    /// The rows the menu shows now, soonest first, each with when it brings the tab back.
    public static func offered(now: Date, calendar: Calendar = .current) -> [(choice: SnoozeChoice, date: Date)] {
        allCases.compactMap { c in c.date(from: now, calendar: calendar).map { (c, $0) } }
    }

    /// The row's words, with the time it comes back ("Tomorrow, 9:00 AM").
    public func title(_ date: Date, calendar: Calendar = .current, locale: Locale = L10n.dateLocale()) -> String {
        let time = SnoozeTime.clock(date, calendar: calendar, locale: locale)
        let dayAndTime = SnoozeTime.dayAndClock(date, calendar: calendar, locale: locale)
        switch self {
        case .hour: return L10n.tr("In 1 Hour, \(time)")
        case .morning: return L10n.tr("This Morning, \(time)")
        case .evening: return L10n.tr("This Evening, \(time)")
        case .tomorrow: return L10n.tr("Tomorrow, \(time)")
        case .weekend: return L10n.tr("This Weekend, \(dayAndTime)")
        case .nextWeek: return L10n.tr("Next Week, \(dayAndTime)")
        }
    }
}

public enum SnoozeTime {
    private static func format(_ template: String, _ date: Date, _ calendar: Calendar, _ locale: Locale) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    static func clock(_ date: Date, calendar: Calendar, locale: Locale) -> String { format("jmm", date, calendar, locale) }
    static func dayAndClock(_ date: Date, calendar: Calendar, locale: Locale) -> String { format("EEEjmm", date, calendar, locale) }

    /// "Snoozed until 6:00 PM" for a tab back today, with its day for one back later: the toast's and the Library's line.
    public static func until(_ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = L10n.dateLocale()) -> String {
        let when = calendar.isDate(date, inSameDayAs: now) ? clock(date, calendar: calendar, locale: locale)
            : dayAndClock(date, calendar: calendar, locale: locale)
        return L10n.tr("Snoozed until \(when)")
    }
}

/// The snoozed tabs and when each comes back (snoozed-tabs.json in the data folder, this Mac's own: not synced, so two
/// Macs never both bring one back). The tabs themselves are in the Archive.
public struct SnoozedTabs: Codable, Equatable, Sendable {
    /// Tab id → when it comes back.
    private var until: [String: Date] = [:]

    public init() {}

    public var isEmpty: Bool { until.isEmpty }
    public var ids: Set<UUID> { Set(until.keys.compactMap(UUID.init(uuidString:))) }
    public func date(_ id: UUID) -> Date? { until[id.uuidString] }

    public mutating func snooze(_ id: UUID, until date: Date) { until[id.uuidString] = date }
    public mutating func remove(_ id: UUID) { until[id.uuidString] = nil }

    /// Only tabs still in the Archive stay snoozed: one restored, or removed there, is done.
    public mutating func keep(archived: Set<UUID>) { until = until.filter { UUID(uuidString: $0.key).map(archived.contains) == true } }

    /// The tabs due back, the latest due last, so the one that came due last ends on top.
    public func due(now: Date) -> [UUID] {
        until.filter { $0.value.timeIntervalSince(now) <= 0 }
            .sorted { ($0.value.timeIntervalSinceReferenceDate, $0.key) < ($1.value.timeIntervalSinceReferenceDate, $1.key) }
            .compactMap { UUID(uuidString: $0.key) }
    }

    /// The tabs that can be snoozed: a page in Today. A pinned tab stays where it is, an empty tab has nothing to come back
    /// to, an incognito one leaves no trace, and a live folder's item belongs to its folder.
    public static func canSnooze(pinned: Bool, empty: Bool, incognito: Bool, liveItem: Bool) -> Bool {
        !pinned && !empty && !incognito && !liveItem
    }

    /// The toast when tabs come back.
    public static func backText(titles: [String]) -> String {
        titles.count == 1 ? L10n.tr("Back from snooze: \(titles[0])") : L10n.plural("%lld snoozed tabs are back", titles.count)
    }
}
