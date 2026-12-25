/// A hardware keyboard's shortcuts on the iPad (and an iPhone with a keyboard attached).
///
/// ⌘T opens the search for a new tab, as it does in Arc Search on the iPad. ⌘L opens it on the
/// page's address (Safari's key on the iPad too) and Escape puts the sheet away, as Cra's Mac
/// keys do. ⌘N opens a window where there can be more than one, and ⌘W closes the tab, both the
/// Mac's: iPadOS's own ⌘W would close the whole window.
public enum MobileKeyCommands {
    public enum Key: Equatable {
        case character(String)
        case escape
    }

    public enum Command: String, CaseIterable {
        case newTab, openLocation, closeSearch, newWindow, closeTab

        public var key: Key {
            switch self {
            case .newTab: .character("t")
            case .openLocation: .character("l")
            case .closeSearch: .escape
            case .newWindow: .character("n")
            case .closeTab: .character("w")
            }
        }

        /// Pressed with ⌘.
        public var withCommand: Bool { self != .closeSearch }

        public var title: String {
            switch self {
            case .newTab: L10n.tr("New Tab")
            case .openLocation: L10n.tr("Open Location")
            case .closeSearch: L10n.tr("Close Search")
            case .newWindow: L10n.tr("New Window")
            case .closeTab: L10n.tr("Close Tab")
            }
        }
    }

    public enum Effect: Equatable {
        /// The search sheet, empty; what is chosen opens in a new tab (the + pill).
        case search
        /// The search sheet with the shown page's address, selected (`MobileAddressEdit`).
        case editAddress
        case closeSearch
        case newWindow
        /// The page on screen goes to the archive.
        case closeTab
    }

    /// What `command` does now, or nil when it does nothing. A command that does nothing is not
    /// claimed, so its key still reaches the page: Escape closes a page's own dialog or video.
    /// `covered`: something else is over the browser (Settings, the page menu, onboarding, a summary).
    /// `windows`: the device can have more than one window. A new one opens whatever this one shows.
    public static func effect(of command: Command, searching: Bool, hasPage: Bool, covered: Bool, windows: Bool = false) -> Effect? {
        if command == .newWindow { return windows ? .newWindow : nil }
        guard !covered else { return nil }
        switch command {
        case .newTab: return searching ? nil : .search
        case .openLocation: return searching ? nil : hasPage ? .editAddress : .search
        case .closeSearch: return searching ? .closeSearch : nil
        case .closeTab: return hasPage && !searching ? .closeTab : nil
        case .newWindow: return nil
        }
    }
}
