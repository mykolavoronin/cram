import AppKit
import CraEngine
import Observation
import WebKit

/// The profile's extensions on the pages Safari's engine plays (docs/protected-media.md, "Extensions"): WebKit runs a copy of
/// each chosen one through Apple's own web extension support (WKWebExtension, macOS 15.4). It works on the page beside the
/// player and never touches FairPlay. What runs and what it may do is CraCore's WebKitExtensionPlan. This is the part any
/// macOS can call; before 15.4 every call does nothing.
@MainActor
enum WebKitExtensionPages {
    @Observable
    final class Kept {
        fileprivate(set) var choices: WebKitExtensionChoices
        /// Extensions WebKit couldn't load: they go on as if turned off, so their popup still opens from Chromium.
        fileprivate(set) var failed: Set<String> = []
        init(_ choices: WebKitExtensionChoices) { self.choices = choices }
    }

    private static let file = JSONStore<WebKitExtensionChoices>("webkit-extensions.json")
    private static let kept = Kept(file.load(or: { WebKitExtensionChoices() }))
    static var choices: WebKitExtensionChoices { kept.choices }

    /// `defaults write dk.kildahl.cra webKitExtensions -bool NO` leaves WebKit pages without extensions.
    static let isSupported: Bool = {
        guard #available(macOS 15.4, *) else { return false }
        return UserDefaults.standard.object(forKey: "webKitExtensions") as? Bool ?? true
    }()

    static func runs(_ id: String) -> Bool { isSupported && choices.runs(id) && !kept.failed.contains(id) }

    /// The extension's Run on Safari's Engine Pages, kept and in force at once, on open pages too.
    static func choose(_ on: Bool, for id: String) {
        kept.choices = choices.choosing(on, for: id)
        kept.failed.remove(id)
        file.saveNow(kept.choices)
        CraLog.note("webkit extension \(id.prefix(8)): \(on ? "on" : "off")")
        reconcile()
    }

    fileprivate static func failed(_ id: String) { kept.failed.insert(id) }

    /// The extensions of every profile with a WebKit page open, as they are installed and turned on now.
    static func reconcile() {
        guard #available(macOS 15.4, *) else { return }
        WebKitExtensionHost.hosts.values.forEach { $0.reconcile() }
    }

    static func attach(to configuration: WKWebViewConfiguration, profilePath: String?, incognito: Bool) {
        guard #available(macOS 15.4, *), isSupported else { return }
        configuration.webExtensionController = WebKitExtensionHost.host(profilePath: profilePath, incognito: incognito).controller
    }

    static func opened(_ browser: WebKitBrowser, _ web: WKWebView) {
        guard #available(macOS 15.4, *) else { return }
        WebKitExtensionHost.host(of: web)?.open(browser, web)
    }

    static func activated(_ browser: WebKitBrowser) {
        guard #available(macOS 15.4, *), let web = browser.webView else { return }
        WebKitExtensionHost.host(of: web)?.activate(browser)
    }

    static func closed(_ browser: WebKitBrowser) {
        guard #available(macOS 15.4, *), let web = browser.webView else { return }
        WebKitExtensionHost.host(of: web)?.close(browser)
    }

    /// Runs the extension's action on the page; its popup hangs from `point` (screen points). False when WebKit has no copy
    /// of it running (still loading, or it couldn't load).
    static func run(_ id: String, on browser: CraBrowser, from point: NSPoint, in window: NSWindow) -> Bool {
        guard #available(macOS 15.4, *), let page = browser as? WebKitBrowser, let web = page.webView else { return false }
        return WebKitExtensionHost.host(of: web)?.run(id, on: page, from: point, in: window) ?? false
    }

    static func endIncognitoSession() {
        guard #available(macOS 15.4, *) else { return }
        WebKitExtensionHost.hosts["incognito"] = nil
    }

    /// A deleted profile's extension storage goes with its WebKit data (WebKitStores.removeProfile).
    static func removeProfile(folderName name: String) {
        guard #available(macOS 15.4, *) else { return }
        WebKitExtensionHost.hosts[name] = nil
        let configuration = WKWebExtensionController.Configuration(identifier: WebKitStores.identifier(forProfileKey: "extensions|\(name)"))
        let controller = WKWebExtensionController(configuration: configuration)
        let types = WKWebExtensionController.allExtensionDataTypes
        controller.fetchDataRecords(ofTypes: types) { records in
            guard !records.isEmpty else { return }
            controller.removeData(ofTypes: types, from: records) {}
        }
    }
}

/// One profile's extensions in WebKit, or the incognito session's: one controller, one window as the extensions see it, and
/// the profile's WebKit pages as its tabs. Chromium's tabs aren't listed: WebKit's copy can't act on them.
@available(macOS 15.4, *)
@MainActor
final class WebKitExtensionHost: NSObject, WKWebExtensionControllerDelegate {
    /// By WebKitStores.profileKey, "incognito" for the incognito session.
    static var hosts: [String: WebKitExtensionHost] = [:]

    static func host(profilePath: String?, incognito: Bool) -> WebKitExtensionHost {
        let key = incognito ? "incognito" : WebKitStores.profileKey(profilePath)
        if let host = hosts[key] { return host }
        let host = WebKitExtensionHost(profilePath: profilePath, incognito: incognito)
        hosts[key] = host
        host.reconcile()
        return host
    }

    static func host(of web: WKWebView) -> WebKitExtensionHost? {
        web.configuration.webExtensionController?.delegate as? WebKitExtensionHost
    }

    let controller: WKWebExtensionController
    let incognito: Bool
    private let profile: String
    private var loaded: [String: (item: WebKitExtensionPlan.Item, context: WKWebExtensionContext)] = [:]
    private var loading: [String: WebKitExtensionPlan.Item] = [:]
    /// Extensions run by hand on a page since launch (WebKitExtensionPlan.opening).
    private var used: Set<String> = []
    private(set) var tabs: [WebKitExtensionTab] = []
    private(set) weak var activeTab: WebKitExtensionTab?
    private(set) lazy var window = WebKitExtensionWindow(host: self)
    private var ownWindows: [WebKitExtensionOwnWindow] = []
    /// Where the popup of the action just run hangs.
    private var popupPlace: (window: NSWindow, point: NSPoint)?

    private init(profilePath: String?, incognito: Bool) {
        self.incognito = incognito
        // Incognito pages carry no profile: the extensions are the default profile's that are allowed there.
        profile = WebKitStores.profileKey(profilePath)
        let configuration = incognito ? WKWebExtensionController.Configuration.nonPersistent()
            : WKWebExtensionController.Configuration(identifier: WebKitStores.identifier(forProfileKey: "extensions|\(profile)"))
        configuration.defaultWebsiteDataStore = WebKitStores.store(profilePath: profilePath, incognito: incognito)
        controller = WKWebExtensionController(configuration: configuration)
        super.init()
        controller.delegate = self
        controller.didOpenWindow(window)
        controller.didFocusWindow(window)
    }

    // MARK: Extensions

    private var wanted: [WebKitExtensionPlan.Item] {
        let settings = ExtensionStore.liveExtensionSettings(inProfile: profile) ?? [:]
        return ExtensionStore.shared.entries(inProfile: profile, incognito: incognito)
            .filter { WebKitExtensionPages.runs($0.extensionID) }
            .map { e in
                WebKitExtensionPlan.Item(id: e.extensionID, version: e.version, folder: ExtensionStore.loadFolder(e.url).path,
                                         grantsSites: WebKitExtensionPlan.Item.grantsSites(settings: settings[e.extensionID] as? [String: Any]))
            }
    }

    func reconcile() {
        let wanted = wanted
        let changes = WebKitExtensionPlan.changes(loaded: loaded.values.map(\.item) + loading.values, wanted: wanted)
        for id in changes.unload {
            loading[id] = nil
            if let old = loaded.removeValue(forKey: id) { try? controller.unload(old.context) }
        }
        for item in changes.load {
            loading[item.id] = item
            Task { await load(item) }
        }
    }

    private func load(_ item: WebKitExtensionPlan.Item) async {
        do {
            let found = try await WKWebExtension(resourceBaseURL: URL(fileURLWithPath: item.folder, isDirectory: true))
            // Turned off, or updated, while it was being read.
            guard loading[item.id] == item else { return }
            let context = WKWebExtensionContext(for: found)
            // The same identity every launch, so what it stored is still its own.
            context.uniqueIdentifier = item.id
            if let base = URL(string: "webkit-extension://\(item.id)/") { context.baseURL = base }
            context.hasAccessToPrivateData = incognito
            for permission in found.requestedPermissions {
                let withheld = WebKitExtensionPlan.withheldPermissions.contains(permission.rawValue)
                context.setPermissionStatus(withheld ? .deniedExplicitly : .grantedExplicitly, for: permission)
            }
            if item.grantsSites {
                for pattern in found.allRequestedMatchPatterns { context.setPermissionStatus(.grantedExplicitly, for: pattern) }
            }
            try controller.load(context)
            loading[item.id] = nil
            loaded[item.id] = (item, context)
            CraLog.note("webkit extension \(item.id.prefix(8)) \(item.version): running")
        } catch {
            guard loading[item.id] == item else { return }
            loading[item.id] = nil
            WebKitExtensionPages.failed(item.id)
            CraLog.note("webkit extension \(item.id.prefix(8)) \(item.version): couldn't load: \(error.localizedDescription)")
        }
    }

    func run(_ id: String, on browser: WebKitBrowser, from point: NSPoint, in window: NSWindow) -> Bool {
        guard let context = loaded[id]?.context, let tab = tabs.first(where: { $0.browser === browser }) else { return false }
        activate(browser)
        used.insert(id)
        popupPlace = (window, point)
        CraLog.note("webkit extension \(id.prefix(8)): run")
        context.performAction(for: tab)
        return true
    }

    // MARK: Pages

    func open(_ browser: WebKitBrowser, _ web: WKWebView) {
        let tab = WebKitExtensionTab(browser: browser, web: web, host: self)
        tabs.append(tab)
        controller.didOpenTab(tab)
        if activeTab == nil { activate(browser) }
    }

    func activate(_ browser: WebKitBrowser) {
        guard let tab = tabs.first(where: { $0.browser === browser }), tab !== activeTab else { return }
        let previous = activeTab
        activeTab = tab
        controller.didActivateTab(tab, previousActiveTab: previous)
    }

    func close(_ browser: WebKitBrowser) {
        guard let i = tabs.firstIndex(where: { $0.browser === browser }) else { return }
        let tab = tabs.remove(at: i)
        tab.end()
        if activeTab === tab { activeTab = nil }
        controller.didCloseTab(tab, windowIsClosing: false)
        if activeTab == nil, let next = tabs.last?.browser { activate(next) }
    }

    // MARK: WKWebExtensionControllerDelegate

    func webExtensionController(_ controller: WKWebExtensionController, openWindowsFor extensionContext: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        [window] + ownWindows.filter { $0.context === extensionContext }
    }

    func webExtensionController(_ controller: WKWebExtensionController, focusedWindowFor extensionContext: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        ownWindows.first { $0.context === extensionContext && $0.isKey } ?? window
    }

    func webExtensionController(_ controller: WKWebExtensionController, openNewTabUsing configuration: WKWebExtension.TabConfiguration,
                                for extensionContext: WKWebExtensionContext, completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void) {
        completionHandler(open(configuration.url, frame: .null, for: extensionContext)?.tab, nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController, openNewWindowUsing configuration: WKWebExtension.WindowConfiguration,
                                for extensionContext: WKWebExtensionContext, completionHandler: @escaping ((any WKWebExtensionWindow)?, (any Error)?) -> Void) {
        completionHandler(open(configuration.tabURLs.first, frame: configuration.frame, for: extensionContext), nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController, openOptionsPageFor extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any Error)?) -> Void) {
        _ = open(extensionContext.optionsPageURL, frame: .null, for: extensionContext)
        completionHandler(nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action,
                                for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        let page = activeTab?.browser?.webView?.window
        let place = popupPlace ?? page.map { ($0, NSPoint(x: $0.frame.maxX - 16, y: $0.frame.maxY - CraMetrics.toolbarHeight)) }
        popupPlace = nil
        guard let place, let content = place.window.contentView, let popover = action.popupPopover else {
            CraLog.note("webkit extension \(context.uniqueIdentifier.prefix(8)): no place for its popup")
            return completionHandler(CocoaError(.featureUnsupported))
        }
        let at = content.convert(place.window.convertPoint(fromScreen: place.point), from: nil)
        popover.show(relativeTo: NSRect(x: at.x - 1, y: at.y - 1, width: 2, height: 2), of: content, preferredEdge: content.isFlipped ? .maxY : .minY)
        CraLog.note("webkit extension \(context.uniqueIdentifier.prefix(8)): popup shown")
        completionHandler(nil)
    }

    /// An address an extension opens: its own page in a window here, a website as a tab from the page in front.
    private func open(_ url: URL?, frame: CGRect, for context: WKWebExtensionContext) -> WebKitExtensionOwnWindow? {
        switch WebKitExtensionPlan.opening(url, base: context.baseURL, used: used.contains(context.uniqueIdentifier)) {
        case .nothing: return nil
        case .tab:
            if let url, let browser = activeTab?.browser {
                browser.delegate?.browser(browser, requestsNewTabWithURL: url.absoluteString, inBackground: false)
            }
            return nil
        case .ownWindow:
            guard let url, let configuration = context.webViewConfiguration else { return nil }
            let own = WebKitExtensionOwnWindow(url: url, frame: frame, configuration: configuration, context: context, incognito: incognito) { [weak self] own in
                self?.ownWindows.removeAll { $0 === own }
                self?.controller.didCloseTab(own.tab, windowIsClosing: true)
                self?.controller.didCloseWindow(own)
            }
            ownWindows.append(own)
            controller.didOpenWindow(own)
            controller.didOpenTab(own.tab)
            own.show()
            return own
        }
    }
}

/// The profile's WebKit pages as one window. Every page is in it, a Peek's and a Little Window's too: a page WebKit can't
/// place in a window gets no answers for its content scripts.
@available(macOS 15.4, *)
@MainActor
final class WebKitExtensionWindow: NSObject, WKWebExtensionWindow {
    private weak var host: WebKitExtensionHost?
    init(host: WebKitExtensionHost) { self.host = host }

    private var shown: NSWindow? { host?.activeTab?.browser?.webView?.window }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { host?.tabs ?? [] }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { host?.activeTab }
    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType { .normal }
    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState { .normal }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { host?.incognito ?? false }
    func frame(for context: WKWebExtensionContext) -> CGRect { shown?.frame ?? .null }
    func screenFrame(for context: WKWebExtensionContext) -> CGRect { shown?.screen?.frame ?? .null }
}

/// One WebKit page as a tab.
@available(macOS 15.4, *)
@MainActor
final class WebKitExtensionTab: NSObject, WKWebExtensionTab {
    private(set) weak var browser: WebKitBrowser?
    private weak var web: WKWebView?
    private weak var host: WebKitExtensionHost?
    private var observations: [NSKeyValueObservation] = []

    init(browser: WebKitBrowser, web: WKWebView, host: WebKitExtensionHost) {
        self.browser = browser
        self.web = web
        self.host = host
        super.init()
        observations = [
            web.observe(\.url) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed(.URL) } },
            web.observe(\.title) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed(.title) } },
            web.observe(\.isLoading) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed(.loading) } },
        ]
    }

    private func changed(_ what: WKWebExtension.TabChangedProperties) { host?.controller.didChangeTabProperties(what, for: self) }

    func end() {
        observations.forEach { $0.invalidate() }
        observations = []
    }

    func webView(for context: WKWebExtensionContext) -> WKWebView? { web }
    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { host?.window }
    func indexInWindow(for context: WKWebExtensionContext) -> Int { host?.tabs.firstIndex { $0 === self } ?? NSNotFound }
    func isSelected(for context: WKWebExtensionContext) -> Bool { host?.activeTab === self }

    /// Through Cra, so an address that plays in Chromium moves there.
    func loadURL(_ url: URL, for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        browser?.loadURL(url.absoluteString)
        completionHandler(nil)
    }
}

/// A page of the extension's own (its options, a popup it pops out to unlock) in a plain window: only a web view with the
/// extension's configuration can show it.
@available(macOS 15.4, *)
@MainActor
final class WebKitExtensionOwnWindow: NSObject, WKWebExtensionWindow, NSWindowDelegate {
    @MainActor
    final class Tab: NSObject, WKWebExtensionTab {
        fileprivate let web: WKWebView
        fileprivate weak var owner: WebKitExtensionOwnWindow?
        fileprivate init(_ web: WKWebView) { self.web = web }

        func webView(for context: WKWebExtensionContext) -> WKWebView? { web }
        func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { owner }
        func indexInWindow(for context: WKWebExtensionContext) -> Int { 0 }
        func isSelected(for context: WKWebExtensionContext) -> Bool { true }
        func close(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
            owner?.panel.close()
            completionHandler(nil)
        }
    }

    let tab: Tab
    let context: WKWebExtensionContext
    private let panel: NSWindow
    private let incognito: Bool
    private let onClose: (WebKitExtensionOwnWindow) -> Void
    var isKey: Bool { panel.isKeyWindow }

    init(url: URL, frame: CGRect, configuration: WKWebViewConfiguration, context: WKWebExtensionContext, incognito: Bool,
         onClose: @escaping (WebKitExtensionOwnWindow) -> Void) {
        // The size the extension asks for, within reason; WebKit leaves out what it didn't give (NaN).
        let width = frame.width.isFinite && frame.width > 0 ? min(max(frame.width, 320), 1200) : 480
        let height = frame.height.isFinite && frame.height > 0 ? min(max(frame.height, 240), 1000) : 640
        let size = NSRect(x: 0, y: 0, width: width, height: height)
        tab = Tab(WKWebView(frame: size, configuration: configuration))
        self.context = context
        self.incognito = incognito
        self.onClose = onClose
        panel = NSWindow(contentRect: size, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init()
        tab.owner = self
        panel.isReleasedWhenClosed = false
        panel.title = context.webExtension.displayName ?? ""
        panel.contentView = tab.web
        panel.delegate = self
        tab.web.load(URLRequest(url: url))
    }

    func show() {
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { onClose(self) }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { [tab] }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { tab }
    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType { .popup }
    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState { .normal }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { incognito }
    func frame(for context: WKWebExtensionContext) -> CGRect { panel.frame }
    func screenFrame(for context: WKWebExtensionContext) -> CGRect { panel.screen?.frame ?? .null }
    func focus(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        panel.makeKeyAndOrderFront(nil)
        completionHandler(nil)
    }
    func close(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        panel.close()
        completionHandler(nil)
    }
}
