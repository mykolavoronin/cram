import Foundation

/// Autopilot's commands: the panel that starts a task, a new schedule, the window with the schedules and results, and one for each saved prompt
/// in the command bar, "Run <name>".
public enum AutopilotCommand {
    public static let start = "autopilot"
    public static let schedule = "autopilotSchedule"
    public static let tasks = "autopilotTasks"
    private static let promptPrefix = "autopilotPrompt:"
    public static let symbol = "wand.and.stars"
    /// Words that list the saved prompts, for somebody who forgot their names.
    public static let triggers = ["run", "prompt", "saved prompt", "skill", "autopilot"]

    public static func id(_ prompt: SavedPrompt) -> String { promptPrefix + prompt.id.uuidString }

    public static func prompt(in id: String) -> UUID? {
        id.hasPrefix(promptPrefix) ? UUID(uuidString: String(id.dropFirst(promptPrefix.count))) : nil
    }

    public static func title(_ prompt: SavedPrompt) -> String { L10n.tr("Run \(prompt.name)") }
}

extension AutopilotWords {
    /// When a schedule runs, in one line.
    public static func timing(_ timing: AutopilotTiming, calendar: Calendar = .autoupdatingCurrent, locale: Locale = L10n.dateLocale()) -> String {
        var calendar = calendar
        calendar.locale = locale
        func time(_ hour: Int, _ minute: Int) -> String {
            // A day no clock changes on.
            let day = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: 2026, month: 1, day: 15, hour: hour, minute: minute).date
            return day.map { date($0, time: true, day: false, calendar: calendar, locale: locale) } ?? ""
        }
        switch timing {
        case .once(let at): return L10n.tr("Once, \(date(at, time: true, day: true, calendar: calendar, locale: locale))")
        case .daily(let hour, let minute): return L10n.tr("Every day at \(time(hour, minute))")
        case .weekly(let days, let hour, let minute):
            let shown = weekdays(calendar).filter(days.contains).map { weekday($0, locale: locale) }.joined(separator: ", ")
            return L10n.tr("Every week on \(shown) at \(time(hour, minute))")
        }
    }

    /// The week's days as the calendar numbers them, from its first.
    public static func weekdays(_ calendar: Calendar = .autoupdatingCurrent) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    /// "Mon".
    public static func weekday(_ day: Int, locale: Locale = L10n.dateLocale()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.shortStandaloneWeekdaySymbols[day - 1]
    }

    /// A date as the list shows it: "15 Jan at 8:00".
    public static func date(_ date: Date, time: Bool = true, day: Bool = true, calendar: Calendar = .autoupdatingCurrent,
                            locale: Locale = L10n.dateLocale()) -> String {
        let style = Date.FormatStyle(date: day ? .abbreviated : .omitted, time: time ? .shortened : .omitted, locale: locale,
                                     calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style)
    }
}
