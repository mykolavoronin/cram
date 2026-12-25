import Foundation

/// A repeating task written in one sentence, "Every Friday at 9, check fares to Lisbon", as the AI tool read it. In any language,
/// which rules of Cram's own could not do. The person sees the time Cram understood before anything is put on the timetable.
public struct AutopilotRequest: Decodable, Equatable, Sendable {
    public enum Repeats: String, Decodable, CaseIterable, Sendable { case once, daily, weekly, unclear }
    public enum Day: String, Decodable, CaseIterable, Sendable {
        case sunday, monday, tuesday, wednesday, thursday, friday, saturday

        /// Calendar's number, 1 for Sunday.
        var number: Int { Self.allCases.firstIndex(of: self)! + 1 }
    }

    public let name: String
    public let task: String
    public let repeats: Repeats
    public let days: [String]
    public let date: String?
    public let time: String?
    /// It is about the page the person has open: "this page", "here". Only then does the task start there.
    public let page: Bool?

    public init(name: String, task: String, repeats: Repeats, days: [String] = [], date: String? = nil, time: String? = nil, page: Bool? = nil) {
        self.name = name
        self.task = task
        self.repeats = repeats
        self.days = days
        self.date = date
        self.time = time
        self.page = page
    }

    public static let instructions = """
    You read one sentence in which a person asks their browser to do something later or again and again, and split it into the \
    task and its time. You don't do the task. Keep the task in the person's language and words, without the part about when. \
    Never add steps, sites or facts the person didn't write. If the sentence doesn't say when or how often, repeats is unclear.
    """

    public static func prompt(_ sentence: String, now: Date, calendar: Calendar) -> String {
        "Now it is \(stamp(now, "EEEE yyyy-MM-dd HH:mm", calendar)).\n\nThe sentence:\n\(SavedPrompt.cleanPrompt(sentence))"
    }

    public static let schema = MaxSchema.object([
        .init("name", .string("A short name for the task, at most five words, in the sentence's language")),
        .init("task", .string("What to do, without when")),
        .init("repeats", .choice(Repeats.allCases.map(\.rawValue), "once: one time only. weekly: on the days listed. unclear: no time is given, or one of these can't say it")),
        .init("days", .array(.choice(Day.allCases.map(\.rawValue), "A day of the week"), "For weekly, the days it runs on. Otherwise empty")),
        .init("date", .optionalString("For once, the day as YYYY-MM-DD")),
        .init("time", .optionalString("The time as HH:MM on a 24-hour clock, null when none is given")),
        .init("page", .boolean("true only when the sentence is about the page open now, as in this page or here")),
    ])

    /// When none is given.
    static let morning = (hour: 9, minute: 0)

    /// The timing it says, nil when Cram can't run at it: unclear, no such time, or one that has passed.
    public func timing(now: Date, calendar: Calendar) -> AutopilotTiming? {
        guard let clock = Self.clock(time) else { return nil }
        switch repeats {
        case .unclear: return nil
        case .daily: return .daily(hour: clock.hour, minute: clock.minute)
        case .weekly:
            let known = days.compactMap(Day.init(rawValue:))
            guard !known.isEmpty, known.count == days.count else { return nil }
            return .weekly(days: Set(known.map(\.number)), hour: clock.hour, minute: clock.minute)
        case .once:
            let parts = (date ?? "").split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = calendar.timeZone
            let wanted = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: clock.hour, minute: clock.minute)
            guard wanted.isValidDate(in: gregorian), let at = gregorian.date(from: wanted), at > now else { return nil }
            return .once(at)
        }
    }

    /// The schedule to show the person, nil when the time or the task is missing.
    public func schedule(startURL: String?, space: UUID?, now: Date, calendar: Calendar) -> AutopilotSchedule? {
        guard !SavedPrompt.cleanPrompt(task).isEmpty, let timing = timing(now: now, calendar: calendar) else { return nil }
        return AutopilotSchedule(name: name, prompt: task, startURL: page == true ? startURL : nil, spaceID: space, timing: timing, now: now, calendar: calendar)
    }

    private static func clock(_ text: String?) -> (hour: Int, minute: Int)? {
        guard let text, !text.isEmpty else { return morning }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 2, let hour = parts[0], let minute = parts[1], (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }

    private static func stamp(_ date: Date, _ format: String, _ calendar: Calendar) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = calendar.timeZone
        f.dateFormat = format
        return f.string(from: date)
    }
}
