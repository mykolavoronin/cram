import Foundation

public enum AutopilotOutcome: String, Codable, CaseIterable, Sendable {
    case done, failed, stopped, missed, interrupted, unanswered

    /// Worth telling a person who isn't looking: everything but a run they stopped themselves.
    public var isToldAbout: Bool { self != .stopped }
}

public enum AutopilotProblem: String, Codable, CaseIterable, Sendable {
    case tooManySteps, tooLong, goingInCircles, pageFailed, localNetwork, toolFailed, noTool, gaveUp, noWindow, unanswered, quit, notRunning, turnedOff
}

/// One run as autopilot.json keeps it: what was asked, every step Cram took, and how it ended. `outcome` is nil while it runs,
/// so a run a crash or a quit cut off is found at the next launch.
public struct AutopilotRun: Codable, Equatable, Identifiable, Sendable {
    public struct Step: Codable, Equatable, Sendable {
        public var text: String
        /// The person was asked and said yes.
        public var approved: Bool

        public init(text: String, approved: Bool = false) {
            self.text = text
            self.approved = approved
        }
    }

    public static let maximumAnswerLength = 8_000

    public var id: UUID
    public var scheduleID: UUID?
    public var title: String
    public var task: String
    public var startedAt: Date
    public var endedAt: Date?
    public var steps: [Step]
    public var outcome: AutopilotOutcome?
    public var problem: AutopilotProblem?
    /// The model's own answer, or why it gave up.
    public var answer: String
    /// The person hasn't opened the result yet.
    public var isUnread: Bool
    /// Seconds spent working, without the wait in line and for the person. Nil in runs older than the field.
    public var worked: TimeInterval?

    public init(id: UUID = UUID(), scheduleID: UUID? = nil, title: String, task: String, startedAt: Date) {
        self.id = id
        self.scheduleID = scheduleID
        self.title = title
        self.task = task
        self.startedAt = startedAt
        steps = []
        answer = ""
        isUnread = false
    }

    private enum CodingKeys: String, CodingKey { case id, scheduleID, title, task, startedAt, endedAt, steps, outcome, problem, answer, isUnread, worked }

    /// An ended run whose outcome a newer Cram named differently loads as failed, never as one still running.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        scheduleID = try? c.decodeIfPresent(UUID.self, forKey: .scheduleID)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        task = (try? c.decodeIfPresent(String.self, forKey: .task)) ?? ""
        endedAt = try? c.decodeIfPresent(Date.self, forKey: .endedAt)
        steps = ((try? c.decodeIfPresent([Lossy<Step>].self, forKey: .steps)) ?? []).compactMap(\.value)
        outcome = (try? c.decodeIfPresent(AutopilotOutcome.self, forKey: .outcome)) ?? (endedAt == nil ? nil : .failed)
        problem = try? c.decodeIfPresent(AutopilotProblem.self, forKey: .problem)
        answer = (try? c.decodeIfPresent(String.self, forKey: .answer)) ?? ""
        isUnread = (try? c.decodeIfPresent(Bool.self, forKey: .isUnread)) ?? false
        worked = try? c.decodeIfPresent(TimeInterval.self, forKey: .worked)
    }

    public func ended(_ outcome: AutopilotOutcome, problem: AutopilotProblem? = nil, answer: String = "", worked: TimeInterval? = nil, at now: Date) -> AutopilotRun {
        var run = self
        run.outcome = outcome
        run.problem = problem
        run.answer = String(answer.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maximumAnswerLength))
        run.endedAt = now
        run.worked = worked
        run.isUnread = outcome.isToldAbout
        return run
    }

    /// The result in one line, for the list and a notification.
    public var summary: String {
        let said = AutopilotText.line(answer, limit: 200)
        if !said.isEmpty { return said }
        if let problem { return AutopilotWords.problem(problem) }
        return outcome.map(AutopilotWords.outcome) ?? steps.last?.text ?? L10n.tr("Reading the page")
    }

    /// The steps the person said yes to, which is all that was sent, bought, posted or deleted.
    public var approvedSteps: [Step] { steps.filter(\.approved) }
}

/// When a run has to give up: too many steps, too much time, or the same thing again and again.
public struct AutopilotLimits: Equatable, Sendable {
    public static let maximumSteps = 40
    /// Time spent working. Waiting for the person doesn't count.
    public static let maximumSeconds: TimeInterval = 600
    public static let maximumFailures = 3
    public static let maximumRepeats = 3
    /// How long a question waits for the person.
    public static let answerWait: TimeInterval = 3600

    public private(set) var steps = 0
    public private(set) var seconds: TimeInterval = 0
    private var failures = 0
    private var repeats = 0
    private var last: String?

    public init() {}

    public var stepsLeft: Int { max(0, Self.maximumSteps - steps) }

    /// Counts a step and says whether the run ends here. `page` is the page as read before the step: the same step on a page
    /// that changed (Load More, the next day in a calendar) is not a repeat.
    public mutating func count(_ signature: String, page: AutopilotPage, failed: Bool, took: TimeInterval) -> AutopilotProblem? {
        steps += 1
        seconds += max(0, took)
        failures = failed ? failures + 1 : 0
        let this = [signature, page.url, page.controls, page.text].joined(separator: "\n")
        repeats = this == last ? repeats + 1 : 1
        last = this
        if failures >= Self.maximumFailures { return .pageFailed }
        if repeats >= Self.maximumRepeats { return .goingInCircles }
        if steps >= Self.maximumSteps { return .tooManySteps }
        return seconds >= Self.maximumSeconds ? .tooLong : nil
    }
}
