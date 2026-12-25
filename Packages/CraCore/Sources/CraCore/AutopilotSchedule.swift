import Foundation

/// A prompt kept under a name, run from the command bar or put on a schedule.
public struct SavedPrompt: Codable, Equatable, Identifiable, Sendable {
    public static let maximumNameLength = 60
    public static let maximumPromptLength = 4_000

    public var id: UUID
    public var name: String
    public var prompt: String

    /// Without a name, the prompt's first words are one.
    public init(id: UUID = UUID(), name: String, prompt: String) {
        self.id = id
        self.prompt = Self.cleanPrompt(prompt)
        self.name = Self.cleanName(name, prompt: prompt)
    }

    public static func cleanPrompt(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumPromptLength))
    }

    public static func cleanName(_ name: String, prompt: String) -> String {
        let given = AutopilotText.line(name, limit: maximumNameLength)
        return given.isEmpty ? AutopilotText.line(prompt, limit: maximumNameLength) : given
    }
}

/// When a schedule runs, in the Mac's own time zone.
public enum AutopilotTiming: Equatable, Sendable {
    case once(Date)
    case daily(hour: Int, minute: Int)
    /// Calendar weekdays, 1 for Sunday.
    case weekly(days: Set<Int>, hour: Int, minute: Int)

    /// The first time after `date`, nil when there is none left. A time the clocks skip in spring runs at the next one there is,
    /// and one they repeat in autumn runs once.
    public func next(after date: Date, calendar: Calendar) -> Date? {
        func next(_ day: Int?, _ hour: Int, _ minute: Int) -> Date? {
            var parts = DateComponents()
            parts.hour = hour
            parts.minute = minute
            parts.weekday = day
            return calendar.nextDate(after: date, matching: parts, matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
        }
        switch self {
        case .once(let at): return at > date ? at : nil
        case .daily(let hour, let minute): return next(nil, hour, minute)
        case .weekly(let days, let hour, let minute): return days.compactMap { next($0, hour, minute) }.min()
        }
    }
}

extension AutopilotTiming: Codable {
    private enum CodingKeys: String, CodingKey { case kind, at, days, hour, minute }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let time = { (hour: try c.decode(Int.self, forKey: .hour), minute: try c.decode(Int.self, forKey: .minute)) }
        let bad = { (key: CodingKeys) in DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "Not a time Cram can run at") }
        func checked(_ t: (hour: Int, minute: Int)) throws -> (hour: Int, minute: Int) {
            guard (0...23).contains(t.hour), (0...59).contains(t.minute) else { throw bad(.hour) }
            return t
        }
        switch try c.decode(String.self, forKey: .kind) {
        case "once": self = .once(try c.decode(Date.self, forKey: .at))
        case "daily":
            let t = try checked(time())
            self = .daily(hour: t.hour, minute: t.minute)
        case "weekly":
            let t = try checked(time())
            let days = Set(try c.decode([Int].self, forKey: .days)).intersection(1...7)
            guard !days.isEmpty else { throw bad(.days) }
            self = .weekly(days: days, hour: t.hour, minute: t.minute)
        default: throw bad(.kind)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .once(let at):
            try c.encode("once", forKey: .kind)
            try c.encode(at, forKey: .at)
        case .daily(let hour, let minute):
            try c.encode("daily", forKey: .kind)
            try c.encode(hour, forKey: .hour)
            try c.encode(minute, forKey: .minute)
        case .weekly(let days, let hour, let minute):
            try c.encode("weekly", forKey: .kind)
            try c.encode(days.sorted(), forKey: .days)
            try c.encode(hour, forKey: .hour)
            try c.encode(minute, forKey: .minute)
        }
    }
}

public struct AutopilotSchedule: Codable, Equatable, Identifiable, Sendable {
    /// A Mac that wakes or a Cram that opens this long after the time still runs it. Later than that, it is Missed, with Run Now.
    public static let grace: TimeInterval = 3 * 3600

    public var id: UUID
    public var name: String
    public var prompt: String
    /// Where it starts, nil for a blank start.
    public var startURL: String?
    /// The space its tab opens in, nil for the one in use.
    public var spaceID: UUID?
    public var timing: AutopilotTiming
    public var isOn: Bool
    /// The time it is next owed, nil once a one-off has run.
    public var nextAt: Date?
    /// The ready-made task it was made from, nil for the person's own.
    public var template: AutopilotTemplate?

    public init(id: UUID = UUID(), name: String, prompt: String, startURL: String? = nil, spaceID: UUID? = nil, timing: AutopilotTiming,
                template: AutopilotTemplate? = nil, now: Date, calendar: Calendar) {
        self.id = id
        self.template = template
        self.prompt = SavedPrompt.cleanPrompt(prompt)
        self.name = SavedPrompt.cleanName(name, prompt: prompt)
        self.startURL = startURL
        self.spaceID = spaceID
        self.timing = timing
        isOn = true
        nextAt = timing.next(after: now, calendar: calendar)
    }

    private enum CodingKeys: String, CodingKey { case id, name, prompt, startURL, spaceID, timing, isOn, nextAt, template }

    /// Without its timing or prompt there is nothing to run, so the entry is dropped by the list.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        prompt = SavedPrompt.cleanPrompt(try c.decode(String.self, forKey: .prompt))
        timing = try c.decode(AutopilotTiming.self, forKey: .timing)
        name = SavedPrompt.cleanName((try? c.decodeIfPresent(String.self, forKey: .name)) ?? "", prompt: prompt)
        startURL = try? c.decodeIfPresent(String.self, forKey: .startURL)
        spaceID = try? c.decodeIfPresent(UUID.self, forKey: .spaceID)
        isOn = (try? c.decodeIfPresent(Bool.self, forKey: .isOn)) ?? true
        nextAt = try? c.decodeIfPresent(Date.self, forKey: .nextAt)
        template = try? c.decodeIfPresent(AutopilotTemplate.self, forKey: .template)
    }

    /// What the clock owes this schedule at `now`.
    public enum Due: Equatable, Sendable {
        case notYet
        case run(Date)
        case missed(Date)
    }

    public func due(now: Date) -> Due {
        guard isOn, let nextAt, nextAt.isAtOrBefore(now) else { return .notYet }
        return now.timeIntervalSince(nextAt) <= Self.grace ? .run(nextAt) : .missed(nextAt)
    }

    /// Counted from now: several mornings missed owe one line, not one each.
    public func advanced(now: Date, calendar: Calendar) -> AutopilotSchedule {
        var s = self
        s.nextAt = timing.next(after: now, calendar: calendar)
        if s.nextAt == nil { s.isOn = false }
        return s
    }

    /// After the time zone or the clock changed: 8:00 means 8:00 here. A time already owed stays owed.
    public func retimed(now: Date, calendar: Calendar) -> AutopilotSchedule {
        guard isOn, let nextAt, nextAt > now else { return self }
        var s = self
        s.nextAt = timing.next(after: now, calendar: calendar)
        return s
    }

    /// Off keeps the schedule. On again, it is owed from its next time, not the ones that passed meanwhile.
    public func turned(on: Bool, now: Date, calendar: Calendar) -> AutopilotSchedule {
        var s = self
        s.nextAt = on ? timing.next(after: now, calendar: calendar) : nil
        s.isOn = on && s.nextAt != nil
        return s
    }
}

/// autopilot.json: the saved prompts, the schedules and the latest runs.
public struct AutopilotLibrary: Codable, Equatable, Sendable {
    public static let maximumRuns = 100
    public static let maximumRunsPerSchedule = 20

    public private(set) var prompts: [SavedPrompt] = []
    public private(set) var schedules: [AutopilotSchedule] = []
    /// Oldest first.
    public private(set) var runs: [AutopilotRun] = []

    public init() {}

    private enum CodingKeys: String, CodingKey { case prompts, schedules, runs }

    /// One entry that can't be read doesn't cost the others.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        prompts = ((try? c.decodeIfPresent([Lossy<SavedPrompt>].self, forKey: .prompts)) ?? []).compactMap(\.value)
        schedules = ((try? c.decodeIfPresent([Lossy<AutopilotSchedule>].self, forKey: .schedules)) ?? []).compactMap(\.value)
        runs = ((try? c.decodeIfPresent([Lossy<AutopilotRun>].self, forKey: .runs)) ?? []).compactMap(\.value)
    }

    // MARK: Prompts

    /// Adds the prompt, or changes the one with its id. Refused without text.
    @discardableResult
    public mutating func keep(_ prompt: SavedPrompt) -> Bool {
        guard !prompt.prompt.isEmpty else { return false }
        if let i = prompts.firstIndex(where: { $0.id == prompt.id }) { prompts[i] = prompt } else { prompts.append(prompt) }
        return true
    }

    public mutating func removePrompt(_ id: UUID) { prompts.removeAll { $0.id == id } }

    // MARK: Schedules

    public func schedule(_ id: UUID?) -> AutopilotSchedule? { schedules.first { $0.id == id } }

    @discardableResult
    public mutating func keep(_ schedule: AutopilotSchedule) -> Bool {
        guard !schedule.prompt.isEmpty else { return false }
        if let i = schedules.firstIndex(where: { $0.id == schedule.id }) { schedules[i] = schedule } else { schedules.append(schedule) }
        return true
    }

    /// Its past runs stay in the list.
    public mutating func removeSchedule(_ id: UUID) { schedules.removeAll { $0.id == id } }

    public mutating func retime(now: Date, calendar: Calendar) {
        schedules = schedules.map { $0.retimed(now: now, calendar: calendar) }
    }

    /// Takes what is owed at `now` off the timetable, oldest first. Each one either runs or gets a run in the list that says why
    /// it didn't: none goes by unseen. `isOn` is Autopilot's own switch.
    public mutating func takeDue(now: Date, calendar: Calendar, isOn: Bool) -> (run: [AutopilotSchedule], missed: [AutopilotRun]) {
        var run: [AutopilotSchedule] = [], missed: [AutopilotRun] = []
        for schedule in schedules.sorted(by: { ($0.nextAt ?? .distantFuture) < ($1.nextAt ?? .distantFuture) }) {
            let at: Date
            switch schedule.due(now: now) {
            case .notYet: continue
            case .run(let date) where isOn:
                at = date
                run.append(schedule)
            case .run(let date), .missed(let date):
                at = date
                let entry = AutopilotRun(scheduleID: schedule.id, title: schedule.name, task: schedule.prompt, startedAt: at)
                    .ended(.missed, problem: isOn ? .notRunning : .turnedOff, at: now)
                missed.append(entry)
                record(entry)
            }
            keep(schedule.advanced(now: now, calendar: calendar))
        }
        return (run, missed)
    }

    // MARK: Runs

    public func runs(of scheduleID: UUID) -> [AutopilotRun] { runs.filter { $0.scheduleID == scheduleID } }

    /// What a repeating task's page shows: its last finished run, the failed and missed ones too.
    public func latest(of scheduleID: UUID) -> AutopilotRun? { runs.last { $0.scheduleID == scheduleID && $0.outcome != nil } }

    /// There is something new to read: the dot on a repeating task's tab.
    public func hasNews(_ scheduleID: UUID) -> Bool { runs.contains { $0.scheduleID == scheduleID && $0.isUnread } }

    /// Its page was looked at.
    public mutating func readAll(of scheduleID: UUID) {
        for i in runs.indices where runs[i].scheduleID == scheduleID { runs[i].isUnread = false }
    }

    public func run(_ id: UUID) -> AutopilotRun? { runs.first { $0.id == id } }

    public var unread: Int { runs.lazy.filter(\.isUnread).count }

    /// Adds the run or replaces it, and drops the oldest ended ones past the limits.
    public mutating func record(_ run: AutopilotRun) {
        if let i = runs.firstIndex(where: { $0.id == run.id }) { runs[i] = run } else { runs.append(run) }
        func trim(to limit: Int, _ counts: (AutopilotRun) -> Bool) {
            var extra = runs.lazy.filter(counts).count - limit
            guard extra > 0 else { return }
            runs.removeAll { old in
                guard extra > 0, counts(old), old.outcome != nil else { return false }
                extra -= 1
                return true
            }
        }
        if let id = run.scheduleID { trim(to: Self.maximumRunsPerSchedule) { $0.scheduleID == id } }
        trim(to: Self.maximumRuns) { _ in true }
    }

    public mutating func read(_ id: UUID) {
        if let i = runs.firstIndex(where: { $0.id == id }) { runs[i].isUnread = false }
    }

    public mutating func removeRun(_ id: UUID) { runs.removeAll { $0.id == id && $0.outcome != nil } }

    /// At launch: a run without an end was cut off when Cram quit. Returns those, now ended.
    public mutating func closeInterrupted(now: Date) -> [AutopilotRun] {
        let cut = runs.filter { $0.outcome == nil }.map { $0.ended(.interrupted, problem: .quit, at: now) }
        cut.forEach { record($0) }
        return cut
    }
}
