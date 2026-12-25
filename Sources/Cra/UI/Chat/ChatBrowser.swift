import AppKit
import CraEngine

/// A chat's page (Cram's own; after Dia's chat): ChatView in a tab or a split pane, as a note's page is (NoteBrowser).
/// The tab's address is `chat://<id>` and the chat `Chats/<id>.json` in the data folder.
final class ChatBrowser: CraBrowser, NativePage {
    nonisolated func owns(_ url: String) -> Bool { url == address }

    private let container: NSView
    private let view: ChatView
    private let address: String
    private var closed = false

    override init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?, incognito: Bool, profilePath: String?) {
        container = NSView(frame: frame)
        address = url ?? ""
        let id = url.flatMap(Chat.id(fromURL:)) ?? UUID()
        view = MainActor.assumeIsolated { ChatView(session: ChatFiles.session(id)) }
        super.init()
        self.delegate = delegate
        MainActor.assumeIsolated {
            container.wantsLayer = true
            container.autoresizesSubviews = true
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
            view.onTitle = { [weak self] title in
                guard let self else { return }
                self.delegate?.browser(self, didChangeTitle: title)
            }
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

    var chatView: ChatView { MainActor.assumeIsolated { view } }

    override var containerView: NSView { container }
    override func zoomLevel() -> Double { MainActor.assumeIsolated { view.zoom } }
    override func setZoomLevel(_ level: Double) { MainActor.assumeIsolated { view.zoom = level } }
    override var hostWindow: NSWindow? { nil }
    override var currentURL: String { address }
    override var currentTitle: String { MainActor.assumeIsolated { view.session.chat.title } }
    override var isLoading: Bool { false }
    override var hasCommittedLoad: Bool { true }
    override var canGoBack: Bool { false }
    override var canGoForward: Bool { false }
    override var isCreated: Bool { !closed }
    override var isClosed: Bool { closed }
    override var hasDevTools: Bool { false }

    /// Another address typed into a chat's tab goes to a page of its own, as a note's does.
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
        MainActor.assumeIsolated { if focused { view.focus() } }
    }
    override func probeBackgroundColor() {
        let paper = MainActor.assumeIsolated { view.paper }
        delegate?.browser?(self, didReportBackgroundColor: paper)
        delegate?.browser(self, didReportThemeColor: paper)
    }
    override func executeJavaScript(_ script: String) {}
    override func evaluate(inIsolatedWorld world: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "a chat has no page") }
    }
    override func sendDevToolsMethod(_ method: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "\(method): a chat has no page") }
    }
    override func sslStatus() -> CraSSLStatus? { nil }
    override func print() {}
    override func notifyMoveOrResizeStarted() {}

    override func close() {
        guard !closed else { return }
        closed = true
        MainActor.assumeIsolated {
            view.leave()
            view.removeFromSuperview()
        }
        DispatchQueue.main.async { [self] in delegate?.browserDidClose(self) }
    }
}

extension ChatBrowser {
    /// A chat's address gets its page, any other what it had (NoteBrowser.register, called first).
    static func register() {
        SuggestionEngine.chatAnswers = { ChatModel.canAnswer }
        TabCardController.relatedPages = { await MainWindowController.relatedPages($0) }
        let isOther = PageEngines.isNativePage, other = PageEngines.nativePage
        PageEngines.isNativePage = { Chat.id(fromURL: $0) != nil || isOther?($0) ?? false }
        PageEngines.nativePage = { frame, url, delegate, incognito, profilePath in
            guard Chat.id(fromURL: url) != nil else { return other?(frame, url, delegate, incognito, profilePath) }
            return ChatBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        }
    }
}
