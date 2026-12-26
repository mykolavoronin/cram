import AppKit
import CraEngine

/// Connect Your Apps (Cram's own; after Dia's page of connected tools): ConnectView in a tab or a split pane, as a chat's page
/// is (ChatBrowser).
final class ConnectBrowser: CraBrowser, NativePage {
    nonisolated func owns(_ url: String) -> Bool { url == address }

    private let container: NSView
    private let view: ConnectView
    private let address: String
    private var closed = false

    override init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?, incognito: Bool, profilePath: String?) {
        container = NSView(frame: frame)
        address = url ?? ConnectPage.address
        view = MainActor.assumeIsolated { ConnectView() }
        super.init()
        self.delegate = delegate
        MainActor.assumeIsolated {
            container.wantsLayer = true
            container.autoresizesSubviews = true
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
            view.onAppearanceChange = { [weak self] in self?.probeBackgroundColor() }
        }
        // Like a page, it reports its address and title a turn later, once the tab holds it.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.closed else { return }
            let title = self.currentTitle
            self.delegate?.browser(self, didChangeURL: self.address)
            self.delegate?.browser(self, didChangeTitle: title)
            self.delegate?.browser?(self, didChangeCommittedLoad: true)
            self.delegate?.browser(self, didChangeLoading: false, canGoBack: false, canGoForward: false)
            self.delegate?.browser(self, didFinishLoadingURL: self.address, title: title, statusCode: 200)
            self.probeBackgroundColor()
        }
    }

    override convenience init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: false, profilePath: nil)
    }

    override convenience init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?, incognito: Bool) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: nil)
    }

    var connectView: ConnectView { MainActor.assumeIsolated { view } }

    override var containerView: NSView { container }
    override func zoomLevel() -> Double { 0 }
    override func setZoomLevel(_ level: Double) {}
    override var hostWindow: NSWindow? { nil }
    override var currentURL: String { address }
    override var currentTitle: String { ConnectPage.title }
    override var isLoading: Bool { false }
    override var hasCommittedLoad: Bool { true }
    override var canGoBack: Bool { false }
    override var canGoForward: Bool { false }
    override var isCreated: Bool { !closed }
    override var isClosed: Bool { closed }
    override var hasDevTools: Bool { false }

    /// Another address typed into its tab goes to a page of its own, as a chat's does.
    override func loadURL(_ url: String) {
        guard url != address else { return }
        _ = delegate?.browser?(self, handsOffNavigationToURL: url, method: "GET")
    }
    override func reload() {}
    override func reloadIgnoringCache() {}
    override func stopLoading() {}
    override func goBack() {}
    override func goForward() {}
    override func setFocused(_ focused: Bool) {
        MainActor.assumeIsolated { if focused { view.window?.makeFirstResponder(view) } }
    }
    override func probeBackgroundColor() {
        let paper = MainActor.assumeIsolated { view.paper }
        delegate?.browser?(self, didReportBackgroundColor: paper)
        delegate?.browser(self, didReportThemeColor: paper)
    }
    override func executeJavaScript(_ script: String) {}
    override func evaluate(inIsolatedWorld world: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "the page of apps is not a web page") }
    }
    override func sendDevToolsMethod(_ method: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "\(method): the page of apps is not a web page") }
    }
    override func sslStatus() -> CraSSLStatus? { nil }
    override func print() {}
    override func notifyMoveOrResizeStarted() {}

    override func close() {
        guard !closed else { return }
        closed = true
        MainActor.assumeIsolated {
            view.removeFromSuperview()
        }
        DispatchQueue.main.async { [self] in delegate?.browserDidClose(self) }
    }
}

extension ConnectBrowser {
    /// Its address gets this page, any other what it had (ChatBrowser.register, called first).
    static func register() {
        let isOther = PageEngines.isNativePage, other = PageEngines.nativePage
        PageEngines.isNativePage = { ConnectPage.isPage($0) || isOther?($0) ?? false }
        PageEngines.nativePage = { frame, url, delegate, incognito, profilePath in
            guard ConnectPage.isPage(url) else { return other?(frame, url, delegate, incognito, profilePath) }
            return ConnectBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        }
    }
}

extension MainWindowController {
    /// Connect Your Apps: the tab that shows it, or a new one.
    func openConnectPage() {
        guard !isIncognito else { return showToast(L10n.tr("Apps aren’t connected in an incognito window")) }
        if let open = store.tabs(under: focusedSpace.todayContainerID).first(where: { $0.tab.map { ConnectPage.isPage($0.url) } ?? false }) {
            store.selectTab(open.id, window: windowID)
        } else {
            _ = store.createTab(url: ConnectPage.address, title: ConnectPage.title, select: true, window: windowID)
        }
        refresh()
    }
}
