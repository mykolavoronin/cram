import Foundation

/// The welcome window's sounds (Elena, 25 Dec 2026): a soft swell in time with each large movement and a slight sound where
/// it ends, nothing that climbs from step to step. Choices in the setup are silent. Files in resources/music, made by
/// scripts/make-welcome-sounds.py.
public enum WelcomeSound: String, CaseIterable, Sendable {
    /// The whole opening: a quiet ground tone, a swell as the colours circle and as they curl, one gentle landing as the
    /// waves rise, and a small last sound as the mark comes to rest.
    case opening
    /// The picture draws aside for the first step or the tour.
    case aside
    /// The picture opens again for the last page.
    case home
    /// The tour: tabs leave for the search button, two pages become one tab, a question goes up.
    case away, join, rise

    /// What going from one page to another sounds like; nil from step to step.
    public static func turning(from old: WelcomeWindow.Page, to new: WelcomeWindow.Page) -> WelcomeSound? {
        guard old != new else { return nil }
        return new == .whole ? .home : .aside
    }

    public static func trying(_ chapter: WelcomeWindow.Chapter) -> WelcomeSound {
        switch chapter {
        case .clear: .away
        case .together: .join
        case .chat: .rise
        }
    }
}
