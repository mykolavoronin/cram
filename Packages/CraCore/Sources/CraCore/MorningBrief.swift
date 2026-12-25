import Foundation

/// A repeating task that comes ready-made. The person still sees what it reads, and when, before it is kept.
public enum AutopilotTemplate: String, Codable, Sendable {
    case morningBrief

    public var symbol: String {
        switch self {
        case .morningBrief: "sun.horizon"
        }
    }

    /// The line under its tab's name while its latest result is unread.
    public var news: String {
        switch self {
        case .morningBrief: L10n.tr("Your morning brief is here")
        }
    }
}

/// The Morning Brief: every day at eight, what is new on the person's Favorites, after Dia's.
public enum MorningBrief {
    public static let hour = 8
    /// Each one is a page to open and read, and a run has forty steps.
    public static let siteLimit = 5
    public static var name: String { L10n.tr("The Morning Brief") }

    /// The sites it reads: the Favorites', in their order, each once. A page on this Mac's own network is left out.
    public static func sites(favorites: [String]) -> [String] {
        var seen: [String] = []
        for url in favorites where AutopilotPolicy.isWeb(url) && AutopilotPolicy.isPublic(url) {
            let host = AutopilotPolicy.host(url)
            if !seen.contains(host) { seen.append(host) }
        }
        return Array(seen.prefix(siteLimit))
    }

    /// Nil without a site: there would be nothing to read.
    public static func schedule(favorites: [String], space: UUID?, now: Date, calendar: Calendar) -> AutopilotSchedule? {
        let sites = sites(favorites: favorites)
        guard !sites.isEmpty else { return nil }
        return AutopilotSchedule(name: name, prompt: prompt(sites), spaceID: space, timing: .daily(hour: hour, minute: 0),
                                 template: .morningBrief, now: now, calendar: calendar)
    }

    /// It names the sites, which is what lets Autopilot open them (AutopilotPolicy).
    static func prompt(_ sites: [String]) -> String {
        L10n.tr("Write my morning brief. Open \(sites.joined(separator: ", ")), one after the other. Say what is new there and what needs me today, a line or two for each, the most important first. Only read: don’t open, answer or change anything there. Leave out a site that asks me to sign in, and say so at the end.")
    }
}
