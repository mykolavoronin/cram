import Foundation

/// Refresh Every (not in Arc: Vivaldi's and Opera's periodic reload): a tab's page loads again by itself every so often,
/// for a dashboard, a queue or a live score. Picked per tab in its right-click menu and kept with the tab
/// (auto-refresh.json, this Mac's own) until it is turned off or the tab closes.
public struct AutoRefresh: Codable, Equatable, Sendable {
    /// Tab id → seconds between refreshes.
    private var seconds: [String: Int] = [:]

    public init() {}

    /// The intervals offered, in seconds.
    public static let choices = [30, 60, 300, 900, 1800, 3600]
    /// What the command bar's command turns on.
    public static let usual = 300
    /// How often the app looks for pages that are due, while any tab refreshes itself.
    public static let passInterval: TimeInterval = 10
    /// A page on screen isn't refreshed under someone's hands: this long after the last key, click or scroll it is.
    public static let handsOff: TimeInterval = 5

    public var isEmpty: Bool { seconds.isEmpty }
    public subscript(id: UUID) -> Int? { seconds[id.uuidString] }

    /// An interval that isn't offered (a hand-edited file) turns it off.
    public mutating func set(_ id: UUID, _ interval: Int?) {
        seconds[id.uuidString] = interval.flatMap { Self.choices.contains($0) ? $0 : nil }
    }

    /// Tabs that are gone take their interval with them.
    public mutating func keep(where exists: (UUID) -> Bool) {
        seconds = seconds.filter { UUID(uuidString: $0.key).map(exists) == true && Self.choices.contains($0.value) }
    }

    public static func title(_ seconds: Int) -> String {
        seconds < 60 ? L10n.plural("%lld seconds", seconds)
            : seconds < 3600 ? L10n.plural("%lld minutes", seconds / 60) : L10n.plural("%lld hours", seconds / 3600)
    }

    /// Only pages from the web or a file refresh: a Cra page, an easel or an empty tab has nothing newer to load.
    public static func offered(url: String) -> Bool {
        guard let scheme = URL(string: url)?.scheme?.lowercased() else { return false }
        return ["http", "https", "file"].contains(scheme)
    }

    public struct Page: Equatable, Sendable {
        public var loading: Bool, asleep: Bool, audible: Bool, capturing: Bool, pictureInPicture: Bool, devTools: Bool, onScreen: Bool
        /// Seconds since the last key, click or scroll on this Mac.
        public var idle: TimeInterval

        public init(loading: Bool = false, asleep: Bool = false, audible: Bool = false, capturing: Bool = false,
                    pictureInPicture: Bool = false, devTools: Bool = false, onScreen: Bool = false, idle: TimeInterval = .infinity) {
            self.loading = loading
            self.asleep = asleep
            self.audible = audible
            self.capturing = capturing
            self.pictureInPicture = pictureInPicture
            self.devTools = devTools
            self.onScreen = onScreen
            self.idle = idle
        }
    }

    /// Whether the page is due and nothing would be lost: not while it loads or sleeps, plays sound, is on a call, shows its
    /// video in Picture in Picture or has its Developer Tools open, nor under someone's hands. It is asked again next pass.
    /// Text typed on the page is asked of the page itself, after this.
    public static func refreshes(_ page: Page, every seconds: Int, last: Date, now: Date) -> Bool {
        guard now.timeIntervalSince(last) >= TimeInterval(seconds) else { return false }
        if page.loading || page.asleep || page.audible || page.capturing || page.pictureInPicture || page.devTools { return false }
        return !page.onScreen || page.idle >= handsOff
    }
}
