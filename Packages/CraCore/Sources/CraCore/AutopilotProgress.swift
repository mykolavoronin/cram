import Foundation

/// How a task's tab shows its run: the chat beside the page and the line under the tab's name in the sidebar. One value for both,
/// so they never say different things.
public struct AutopilotProgress: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case queued, working, asking, done, stopped, unfinished }

    public let phase: Phase
    /// The line under the tab's name: the question first, then what it does now, then how it ended.
    public let line: String
    /// The row's dot: something waits for the person.
    public let hasDot: Bool
    /// "Worked for 14 sec", nil while it runs or when nothing was done.
    public let worked: String?

    /// `question` is the open question's title, `isQueued` when another task runs first.
    public init(run: AutopilotRun, question: String? = nil, isQueued: Bool = false, locale: Locale = L10n.dateLocale()) {
        if let outcome = run.outcome {
            phase = switch outcome {
            case .done: .done
            case .stopped: .stopped
            case .failed, .missed, .interrupted, .unanswered: .unfinished
            }
            line = AutopilotWords.outcome(outcome)
            hasDot = run.isUnread
            worked = run.worked.flatMap { $0 >= 1 ? AutopilotWords.worked($0, locale: locale) : nil }
        } else {
            phase = question != nil ? .asking : isQueued ? .queued : .working
            line = question ?? (isQueued ? L10n.tr("Waiting for another task") : run.steps.last?.text ?? L10n.tr("Reading the page"))
            hasDot = question != nil
            worked = nil
        }
    }
}

extension AutopilotWords {
    /// How long a run worked, without the time it waited for the person.
    public static func worked(_ seconds: TimeInterval, locale: Locale = L10n.dateLocale()) -> String {
        let style = Duration.UnitsFormatStyle(allowedUnits: [.minutes, .seconds], width: .abbreviated).locale(locale)
        return L10n.tr("Worked for \(Duration.seconds(Int(seconds)).formatted(style))")
    }
}
