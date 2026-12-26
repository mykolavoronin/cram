import CraCore
import UIKit
import WebKit

/// Cra's windows on the iPad, and what they have in common: the tabs' files, the settings, the favorites and the site
/// icons. `MobileWindows` decides which window has which tabs. An iPhone has one window, and all of this for it alone.
final class BrowserWindows {
    static let shared = BrowserWindows()

    let library = TabLibrary(directory: LaunchOptions.dataDirectory)
    let settings = MobileSettingsStore(directory: LaunchOptions.dataDirectory)
    let favorites = FavoritesStore(directory: LaunchOptions.dataDirectory)
    let macToday = MacTodayTabs(directory: LaunchOptions.dataDirectory)
    let favicons = FaviconStore()

    private struct Entry { weak var browser: BrowserViewController? }
    private var entries: [Entry] = []
    /// Every window's browser that is connected now.
    var browsers: [BrowserViewController] { entries.compactMap(\.browser) }
    private weak var lastActive: BrowserViewController?
    /// Links on their way to a window of their own. Kept here, not in the activity that opens it, so iOS never holds an
    /// incognito page's address.
    private var links: [UUID: (url: URL, incognito: Bool)] = [:]
    /// The command line's page and link (`LaunchOptions`) are the first window's only.
    private var launched = false

    /// Whether this device can have more than one window of Cra: an iPad.
    static var canOpenMore: Bool { UIApplication.shared.supportsMultipleScenes }

    // MARK: Coming and going

    /// The browser for a window that comes on screen, with the tabs that window had, or the one it was opened for.
    func connect(_ session: UISceneSession, activities: Set<NSUserActivity>) -> (browser: BrowserViewController, isFirst: Bool, hasNewTab: Bool) {
        let id = session.persistentIdentifier
        library.windows.connect(id, known: Set(UIApplication.shared.openSessions.map(\.persistentIdentifier)),
                                single: !Self.canOpenMore)
        library.scheduleSave()
        let browser = BrowserViewController(store: TabStore(library: library, window: id), settings: settings)
        entries.removeAll { $0.browser == nil }
        entries.append(Entry(browser: browser))
        let isFirst = !launched
        launched = true
        let hasNewTab = activities.contains { take($0, into: browser) }
        return (browser, isFirst, hasNewTab)
    }

    /// A window went, closed or put away by iPadOS, which doesn't say which: `MobileWindows.disconnect`.
    func disconnect(_ browser: BrowserViewController) {
        if Self.canOpenMore {
            library.windows.disconnect(browser.store.window)
            library.saveNow()
        }
        entries.removeAll { $0.browser == nil || $0.browser === browser }
    }

    /// Windows iPadOS has forgotten. It often says so long after they were closed, or never.
    func close(_ sessions: Set<UISceneSession>) {
        guard Self.canOpenMore else { return }
        library.windows.close(Set(sessions.map(\.persistentIdentifier)))
        library.saveNow()
    }

    func activated(_ browser: BrowserViewController) { lastActive = browser }

    /// Whether `browser` is the one to do what a shortcut, a widget or a link asked: the window it was asked in, else
    /// the one used last.
    func answers(_ browser: BrowserViewController, askedIn window: BrowserViewController?) -> Bool {
        guard let asked = window ?? lastActive else { return true }
        return asked === browser
    }

    /// The window whose tab has this web view, else the one used last.
    func browser(with webView: WKWebView?) -> BrowserViewController? {
        browsers.first { $0.store.loadedPages.contains { $0.webView === webView } } ?? lastActive ?? browsers.first
    }

    // MARK: New windows

    /// ⌘N: a window with no tabs yet, which opens as Cra does.
    func openWindow(from browser: BrowserViewController) { activate(nil, from: browser) }

    /// "Open in New Window" on a link.
    func openWindow(on url: URL, incognito: Bool, from browser: BrowserViewController) {
        let id = UUID()
        links[id] = (url, incognito)
        activate(Self.activity(for: id), from: browser) { [weak self] in self?.links[id] = nil }
    }

    /// "Open in New Window" on a tab: it moves there, page and all.
    func openWindow(movingTab id: UUID, from browser: BrowserViewController) {
        activate(Self.activity(for: id), from: browser)
    }

    /// What opens a window on a tab, also carried by a tab dragged to the screen's edge.
    static func activity(for id: UUID) -> NSUserActivity {
        let activity = NSUserActivity(activityType: activityType)
        activity.userInfo = [MobileNewWindow.idKey: id.uuidString]
        activity.isEligibleForHandoff = false
        return activity
    }

    private static let activityType = MobileNewWindow.activityType(app: Bundle.main.bundleIdentifier ?? "")

    private func activate(_ activity: NSUserActivity?, from browser: BrowserViewController, failed: (() -> Void)? = nil) {
        let options = UIWindowScene.ActivationRequestOptions()
        options.requestingScene = browser.view.window?.windowScene
        let request = UISceneSessionActivationRequest(role: .windowApplication, userActivity: activity, options: options)
        UIApplication.shared.activateSceneSession(for: request) { _ in
            DispatchQueue.main.async { failed?() }
        }
    }

    /// Puts what `activity` names in `browser`'s window: a link in a new tab, or another window's tab with its page as
    /// it is, so nothing typed or playing in it is lost. Returns whether there was anything.
    @discardableResult
    func take(_ activity: NSUserActivity, into browser: BrowserViewController) -> Bool {
        guard activity.activityType == Self.activityType, let raw = activity.userInfo?[MobileNewWindow.idKey] as? String,
              let id = UUID(uuidString: raw) else { return false }
        if let link = links.removeValue(forKey: id) {
            browser.store.open(url: link.url.absoluteString, incognito: link.incognito)
            return true
        }
        guard let from = library.windows.window(of: id), from != browser.store.window else { return false }
        var moved = false
        let move = { [library] in moved = library.windows.move(id, to: browser.store.window, now: Date()) }
        if let source = browsers.first(where: { $0.store.window == from }) {
            source.giveTab(id) {
                let kept = source.store.handOver(id)
                move()
                browser.store.adopt(id, page: kept.page, snapshot: kept.snapshot)
            }
        } else {
            move()
        }
        library.scheduleSave()
        return moved
    }
}
