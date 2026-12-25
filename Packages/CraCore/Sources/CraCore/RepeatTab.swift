import Foundation

/// A repeating task's own tab: pinned, with the task's latest result as its page (Cram's own). The address only points at the
/// schedule in autopilot.json, so a tab synced from another Mac finds none here and says so.
public enum RepeatTab {
    /// `repeat://<schedule id>`, `repeat://new` and `repeat://new-task`.
    public static let scheme = "repeat"
    public static let symbol = "clock.arrow.circlepath", taskSymbol = "cursorarrow.motionlines"
    /// The pages to write a repeating task, or a task to do now, on.
    public static let newRepeat = "\(scheme)://new", newTask = "\(scheme)://new-task"

    public static var newRepeatTitle: String { L10n.tr("New Repeat") }
    public static var newTaskTitle: String { L10n.tr("New Task") }

    public enum Page: Equatable, Sendable { case task(UUID), newRepeat, newTask }

    public static func url(_ schedule: UUID) -> String { "\(scheme)://\(schedule.uuidString)" }

    /// Which of these pages `url` is, nil for any other address.
    public static func page(fromURL url: String) -> Page? {
        switch url {
        case newRepeat: .newRepeat
        case newTask: .newTask
        default: id(fromURL: url).map(Page.task)
        }
    }

    public static func id(fromURL url: String) -> UUID? {
        guard url.hasPrefix("\(scheme)://") else { return nil }
        return UUID(uuidString: String(url.dropFirst(scheme.count + 3)))
    }
}

/// What the sidebar's rows say about Autopilot's work: the line under a tab's name, and its dot. Read once for the whole list.
public struct AutopilotRowNotes: Equatable, Sendable {
    public struct Note: Equatable, Sendable {
        public let line: String
        public let mark: Mark

        public var hasDot: Bool { mark == .question || mark == .news }
    }

    /// What stands at the row's end: three dots while it works, one dot when something waits for the person.
    public enum Mark: Equatable, Sendable { case none, working, question, news }

    private var tabs: [UUID: Note] = [:]
    private var schedules: [UUID: Note] = [:]

    /// `tabs`: the tab each run works or worked in. `questions`: the open question's title by run. `working`: runs that have begun.
    public init(library: AutopilotLibrary, tabs: [UUID: UUID], questions: [UUID: String], working: Set<UUID>,
                calendar: Calendar = .autoupdatingCurrent, locale: Locale = L10n.dateLocale()) {
        func progress(_ run: AutopilotRun) -> Note {
            let p = AutopilotProgress(run: run, question: questions[run.id], isQueued: run.outcome == nil && !working.contains(run.id))
            let mark: Mark = switch p.phase {
            case .queued, .working: .working
            case .asking: .question
            case .done, .stopped, .unfinished: p.hasDot ? .news : .none
            }
            return Note(line: p.line, mark: mark)
        }
        for run in library.runs {
            guard let tab = tabs[run.id] else { continue }
            // A result that was read leaves the row as any tab's.
            self.tabs[tab] = run.outcome == nil || run.isUnread ? progress(run) : nil
        }
        for schedule in library.schedules {
            if let run = library.runs.last(where: { $0.scheduleID == schedule.id && $0.outcome == nil }) {
                schedules[schedule.id] = progress(run)
            } else if let last = library.latest(of: schedule.id), library.hasNews(schedule.id) {
                schedules[schedule.id] = Note(line: last.outcome == .done ? schedule.template?.news ?? last.summary : AutopilotWords.outcome(last.outcome ?? .failed), mark: .news)
            } else {
                schedules[schedule.id] = Note(line: AutopilotWords.when(schedule, calendar: calendar, locale: locale), mark: .none)
            }
        }
    }

    public func note(tab: UUID, url: String) -> Note? { RepeatTab.id(fromURL: url).flatMap { schedules[$0] } ?? tabs[tab] }
}

extension AutopilotWords {
    /// When a repeating task runs, or that it doesn't.
    public static func when(_ schedule: AutopilotSchedule, calendar: Calendar = .autoupdatingCurrent, locale: Locale = L10n.dateLocale()) -> String {
        schedule.isOn ? timing(schedule.timing, calendar: calendar, locale: locale) : L10n.tr("Paused")
    }
}
