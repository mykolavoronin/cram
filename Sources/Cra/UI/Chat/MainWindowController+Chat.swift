import AppKit

/// Opening chats, and which pages one reads. A chat stands beside the page it is about, or fills a tab of its own.
extension MainWindowController {
    /// The chat on screen in this window, the focused one first.
    var chatView: ChatView? {
        guard let current = selectedTabID else { return nil }
        return ([current] + store.paneTabIDs(for: current)).lazy
            .compactMap { (self.browsers.runtime(for: $0)?.browser as? ChatBrowser)?.chatView }.first
    }

    /// Open Chat (⌃⇧C): beside the page in front, going on with the chat it had; the chat that is there already takes the
    /// keys. With no page in front it is a tab of its own.
    func openChat(asking question: String? = nil, from: NSRect? = nil) {
        guard !isIncognito else { return showToast(L10n.tr("Chats aren’t available in an incognito window")) }
        guard let current = selectedTabID, let item = store.item(current), !item.isEmptyTab else { return newChatTab(asking: question, from: from) }
        let panes = store.paneTabIDs(for: current)
        if let open = panes.first(where: { store.item($0)?.tab.map { Chat.id(fromURL: $0.url) != nil } ?? false }),
           let id = store.item(open)?.tab.flatMap({ Chat.id(fromURL: $0.url) }) {
            if open != current { store.selectTab(open, window: windowID) }
            refresh()
            if let view = (browsers.runtime(for: open)?.browser as? ChatBrowser)?.chatView {
                if let question { view.ask(question) }
                view.focus()
            } else {
                ChatFiles.session(id).question = question
            }
            return
        }
        guard panes.count < store.splitPaneLimit else { return showToast(L10n.tr("Cannot Add New Pane")) }
        let session = ChatFiles.session(ChatFiles.chat(beside: current) ?? UUID())
        session.belongs(to: current)
        (session.question, session.flight) = (question, from)
        guard store.addEmptyPane(nextTo: current, placement: .end, url: Chat.url(session.chat.id), title: session.chat.title, window: windowID) != nil else { return }
        // Two panes: the page keeps most of the window. A split of more keeps its sizes.
        if panes.count == 1, let split = store.splitContaining(current), split.children.count == 2 {
            store.setSplitWidthFactors(split.id, [split.children[0]: 1 - ChatLook.paneShare, split.children[1]: ChatLook.paneShare])
        }
        refresh()
    }

    /// The command bar's Ask in a new tab.
    func newChatTab(asking question: String? = nil, from: NSRect? = nil) {
        guard !isIncognito else { return showToast(L10n.tr("Chats aren’t available in an incognito window")) }
        let session = ChatFiles.session(UUID())
        (session.question, session.flight) = (question, from)
        if let pane = selectedTabID, store.item(pane)?.isEmptyTab == true { return loadInSelectedTab(Chat.url(session.chat.id)) }
        _ = store.createTab(url: Chat.url(session.chat.id), title: session.chat.title, select: true, window: windowID)
        refresh()
    }

    /// Ask Cram About This File: a new chat with `files` attached and the cursor in its empty field. Nothing is sent until the
    /// person asks. What a chat can't read is left out with a sentence.
    func askChat(about files: [URL]) {
        guard !isIncognito else { return showToast(L10n.tr("Chats aren’t available in an incognito window")) }
        let session = ChatFiles.session(UUID()), problem = session.attach(files)
        guard !session.chat.files.isEmpty else {
            if let problem { showToast(problem) }
            return
        }
        _ = store.createTab(url: Chat.url(session.chat.id), title: session.chat.title, select: true, window: windowID)
        refresh()
        if let problem { showToast(problem) }
        DispatchQueue.main.async { [weak self] in self?.chatView?.focus() }
    }

    /// Where the command bar's field was on screen, for the question to fly from.
    var commandBarFieldOnScreen: NSRect? {
        if commandBarOnHome { return homePage.boxOnScreen }
        guard let panel = commandPanelIfLoaded, panel.frame.width > 0 else { return nil }
        let height = CommandBarView.height(forRows: 0)
        return NSRect(x: panel.frame.minX, y: panel.frame.maxY - height, width: panel.frame.width, height: height)
    }

    /// New Chat in a chat's + menu: an empty one in the same pane or tab. The one before stays in its file.
    func newChat(inPlaceOf chat: Chat) {
        let url = Chat.url(chat.id)
        guard let current = selectedTabID, let tab = store.paneTabIDs(for: current).first(where: { store.item($0)?.tab?.url == url }) else { return }
        if tab != current { store.selectTab(tab, window: windowID) }
        let session = ChatFiles.session(UUID())
        if let home = chat.tab { session.belongs(to: home) }
        loadInSelectedTab(Chat.url(session.chat.id))
    }

    /// The pages `chat` reads now: what its tab holds and lets it read (SidebarStore.chatContents), then by its + menu
    /// (CraCore ChatPages). What the tab's card keeps from it stays out of All Open Tabs too.
    func chatPages(for chat: Chat) -> [ChatPages.Tab] {
        guard !isIncognito, let current = selectedTabID else { return [] }
        func tab(_ id: UUID) -> ChatPages.Tab? {
            guard !store.isIncognito(item: id), let item = store.item(id), let tab = item.tab else { return nil }
            return .init(id: id, url: tab.url, title: item.displayTitle)
        }
        let panes = store.paneTabIDs(for: current), url = Chat.url(chat.id)
        let shown = panes.contains { store.item($0)?.tab?.url == url }
        let here = Set(shown ? panes : []), space = focusedSpace
        return ChatPages.read(chat.reads, beside: shown ? store.chatContents(of: current).compactMap { tab($0.id) } : [],
                              home: chat.tab.flatMap { here.contains($0) ? nil : tab($0) },
                              open: store.tabs(under: space.todayContainerID).filter { !here.contains($0.id) }.compactMap { tab($0.id) })
    }

    /// The connected apps a question here may read: those of the profile the tab in front is in, none in a container.
    var chatApps: MaxChat.Apps? {
        guard !isIncognito, let current = selectedTabID, store.container(ofItem: current) == nil else { return nil }
        return ConnectedAppsService.shared.source(profile: store.profileID(item: current), incognito: store.isIncognito(item: current))
    }

    /// Find Related Pages in a tab's card: open tabs of its space and pages visited in its profile, compared here on the Mac
    /// (CraCore RelatedPages). They are only offered.
    static func relatedPages(_ id: UUID) async -> [TabContents.Addition] {
        guard let app = NSApp.delegate as? AppDelegate, let main = app.mainWindows.first(where: { $0.selectedTabID == id }),
              !main.isIncognito, !app.store.isIncognito(item: id) else { return [] }
        let store = app.store, space = main.focusedSpace
        let inside = store.tabContents(of: id).map { RelatedPages.Page(title: $0.title, url: $0.address, tab: $0.id) }
        let open = store.tabs(under: space.todayContainerID).compactMap { item in
            item.tab.map { RelatedPages.Page(title: item.displayTitle, url: $0.url, tab: item.id) }
        }
        let profile = store.profileID(space: space.id)
        let visited = store.history.values.filter { CommandBarProfileScope.suggests($0, on: profile) }
        let found = await Task.detached {
            RelatedPages.suggest(for: inside, among: open + visited.map { .init(title: $0.title, url: $0.url, visited: $0.lastVisit) }, now: Date())
        }.value
        return found.map {
            .init(title: $0.title, address: $0.url, tab: $0.tab, reason: $0.tab == nil ? L10n.tr("Visited before") : L10n.tr("Open in another tab"))
        }
    }

    /// Keep as Note: the answer becomes a note in a tab behind this one.
    func keepAsNote(_ markdown: String) {
        guard let id = NoteFiles.create(markdown) else { return showToast(L10n.tr("The note couldn’t be saved")) }
        _ = store.createTab(url: Note.url(id), title: Note.title(of: markdown), select: false, window: windowID)
        showToast(L10n.tr("Kept as a note"))
    }
}
