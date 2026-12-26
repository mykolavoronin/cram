import Foundation

/// A link clicked in another app whose page is already open in a Little Window (Arc for macOS, Nov 2023): that window
/// comes forward again, where a second one with the same page opened before.
public enum LittleWindowReuse {
    /// A Little Window of its own that is open now.
    public struct Window: Equatable, Sendable {
        /// The link it opened, or the address typed in it; nil for a page's pop-up.
        public var opened: String?
        /// The page it shows.
        public var shown: String
        /// The page left the entry it opened on (Back has somewhere to go): server redirects replace that entry, a clicked
        /// link adds one.
        public var wentOn: Bool
        /// It is on the profile the link opens in.
        public var profileFits: Bool
        /// It is on the desktop in front, hidden or minimized. Bringing one forward from another desktop would switch
        /// macOS there, away from the app the link is in (#738).
        public var withinReach: Bool

        public init(opened: String?, shown: String, wentOn: Bool, profileFits: Bool = true, withinReach: Bool = true) {
            self.opened = opened
            self.shown = shown
            self.wentOn = wentOn
            self.profileFits = profileFits
            self.withinReach = withinReach
        }
    }

    /// Which of `windows` (oldest first) comes forward for `link`, the newest that has it; nil opens a new one. A window
    /// has the link while it shows that address, or where the link's redirects ended; not once it went on to another page.
    public static func pick(_ link: String, in windows: [Window]) -> Int? {
        guard isPage(link) else { return nil }
        return windows.lastIndex { w in
            guard w.profileFits, w.withinReach else { return false }
            if same(link, w.shown) { return true }
            return !w.wentOn && w.opened.map { same(link, $0) } == true
        }
    }

    private static func isPage(_ url: String) -> Bool { !url.isEmpty && url != "about:blank" }

    /// The same address, however its scheme and host are typed and with or without the slash after the host.
    static func same(_ a: String, _ b: String) -> Bool { a == b || normal(a) == normal(b) }

    private static func normal(_ url: String) -> String {
        guard var parts = URLComponents(string: url), let host = parts.host else { return url }
        parts.scheme = parts.scheme?.lowercased()
        parts.host = host.lowercased()
        if parts.path.isEmpty { parts.path = "/" }
        return parts.string ?? url
    }
}

/// The Dock icon's rows for Little Windows (Arc for macOS, Nov 2023), under New Window and New Incognito Window. None while
/// no Little Window is open; both when some are hidden and some aren't.
public enum LittleWindowDockRow: String, CaseIterable, Sendable {
    case showAll = "showLittleWindows", hideAll = "hideLittleWindows"

    /// `hidden`: put away with Hide All, or minimized.
    public static func rows(shown: Int, hidden: Int) -> [LittleWindowDockRow] {
        (hidden > 0 ? [.showAll] : []) + (shown > 0 ? [.hideAll] : [])
    }

    public var title: String {
        switch self {
        case .showAll: L10n.tr("Show All Little Windows")
        case .hideAll: L10n.tr("Hide All Little Windows")
        }
    }
}
