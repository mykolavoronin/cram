import AppKit
import CraEngine

/// One conversation while it is open or being answered: the chat, the answer as it arrives, and the views that show it.
/// Views come and go (a tab put to sleep, a second window); an answer under way goes on without them.
@MainActor
final class ChatSession {
    enum Phase: Equatable { case idle, reading, waiting, thinking, writing, working }

    private(set) var chat: Chat
    private(set) var phase = Phase.idle
    /// The answer so far, while one is written.
    private(set) var incoming = ""
    /// The connected app being read for it, and those read so far.
    private(set) var app: ConnectedApp.ID?
    private(set) var used: [ConnectedApp.ID] = []
    /// Why the last question has no whole answer, in a sentence.
    private(set) var problem: String?
    /// A question from the command bar, asked by the view once it is on screen with its page.
    var question: String?
    /// Where on screen that question was typed: the bar flies from there into the chat's field (ChatFlight).
    var flight: NSRect?

    private let watchers = NSHashTable<ChatView>.weakObjects()
    private var task: Task<Void, Never>?
    private var started = Date()
    private var closed = false

    /// The Autopilot task under way in this chat.
    private(set) var run: UUID?

    init(_ chat: Chat) {
        self.chat = chat
        // The chat was closed, or Cra quit, while its task ran.
        guard let open = chat.openRun, let known = AutopilotService.shared.library.run(open) else { return }
        if known.outcome == nil {
            (run, phase) = (open, .working)
            follow(open)
        } else if self.chat.report(known) { ChatFiles.save(self.chat) }
    }

    var isAnswering: Bool { phase != .idle }
    var isWatched: Bool { !watchers.allObjects.isEmpty }

    func watch(_ view: ChatView) { watchers.add(view) }
    func unwatch(_ view: ChatView) {
        watchers.remove(view)
        ChatFiles.letGo(self)
    }

    private func changed() { for view in watchers.allObjects { view.sessionChanged() } }

    // MARK: Asking

    /// Asks `text` with the pages in `tabs`. False when it says nothing, or an answer is still being written.
    func ask(_ text: String, tabs: [ChatPages.Tab], apps: MaxChat.Apps?, engine: MaxEngine, settings: AppSettings) -> Bool {
        guard !isAnswering, chat.ask(text, pages: tabs.map { $0.title.isEmpty ? $0.url : $0.title } + chat.files.map(\.name), at: Date()) else { return false }
        ChatFiles.save(chat)
        answer(tabs: tabs, apps: apps, engine: engine, settings: settings)
        return true
    }

    /// Try Again: the last question once more, with the pages the chat reads now.
    func retry(tabs: [ChatPages.Tab], apps: MaxChat.Apps?, engine: MaxEngine, settings: AppSettings) {
        guard !isAnswering else { return }
        chat.dropLastAnswer()
        answer(tabs: tabs, apps: apps, engine: engine, settings: settings)
    }

    private func answer(tabs: [ChatPages.Tab], apps: MaxChat.Apps?, engine: MaxEngine, settings: AppSettings) {
        guard let messages = chat.messages else { return }
        problem = nil
        incoming = ""
        (app, used) = (nil, [])
        started = Date()
        phase = tabs.isEmpty && chat.files.isEmpty ? .waiting : .reading
        changed()
        let choice = settings.maxChatModels[engine.rawValue] ?? .init()
        let files = chat.files
        task = Task { [weak self] in
            let read = await ChatFileReader.read(files, picturesToo: engine.takesPictures)
            let pages = await ChatPageReader.read(tabs) + read.pages
            guard !Task.isCancelled else { return }
            self?.move(to: .waiting)
            do {
                for try await event in ChatModel.stream(messages, pages: pages, pictures: read.pictures, engine: engine, choice: choice, apps: apps) {
                    guard !Task.isCancelled, let self else { return }
                    switch event {
                    case .reading(let id):
                        app = id
                        changed()
                    case .read(let id), .couldNotRead(let id):
                        app = nil
                        if case .read = event, !used.contains(id) { used.append(id) }
                        changed()
                    case .thinking: if incoming.isEmpty { move(to: .thinking) }
                    case .text(let piece):
                        incoming += piece
                        phase = .writing
                        changed()
                    }
                }
                guard !Task.isCancelled else { return }
                self?.finish()
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                self?.finish(problem: MaxMasterSwitch.problem(engine, error as? MaxCLIError ?? .failed))
            }
        }
    }

    // MARK: A task

    /// Autopilot does `task` in the page this chat is about: its steps, questions and end show here.
    func work(on task: String, run: UUID) {
        guard !isAnswering else { return }
        chat.give(task, run: run, at: Date())
        ChatFiles.save(chat)
        problem = nil
        incoming = ""
        (self.run, phase) = (run, .working)
        follow(run)
    }

    /// The question the task waits on.
    var ask: AutopilotAsk? { run.flatMap(AutopilotService.shared.ask(of:)) }

    private struct Sight: Equatable {
        let run: AutopilotRun?
        let ask: AutopilotAsk?
        let progress: AutopilotProgress?
    }

    /// Shows the run as it is, and again whenever it changes.
    private func follow(_ id: UUID) {
        let service = AutopilotService.shared
        observeChanges(for: self, of: { _ in
            let run = service.library.run(id)
            return Sight(run: run, ask: service.ask(of: id), progress: run.map(service.progress(of:)))
        }) { session, now in
            guard session.run == id, !session.closed else { return }
            if let run = now.run, run.outcome == nil { return session.changed() }
            (session.run, session.phase) = (nil, .idle)
            if let run = now.run { session.chat.report(run) }
            ChatFiles.save(session.chat)
            session.changed()
            ChatFiles.letGo(session)
        }
    }

    private func move(to phase: Phase) {
        guard isAnswering, self.phase != phase else { return }
        self.phase = phase
        changed()
    }

    /// Stop: the tool ends, and what it wrote stays.
    func stop() {
        guard isAnswering else { return }
        if let run { return AutopilotService.shared.stop(run) }
        task?.cancel()
        finish(stopped: true)
    }

    private func finish(problem: String? = nil, stopped: Bool = false) {
        task = nil
        chat.answer(incoming, seconds: Date().timeIntervalSince(started), stopped: stopped, apps: used)
        app = nil
        self.problem = problem
        incoming = ""
        phase = .idle
        if !closed { ChatFiles.save(chat) }
        changed()
        ChatFiles.letGo(self)
    }

    // MARK: What it is about

    func setReads(_ reads: Chat.Reads) {
        guard chat.reads != reads else { return }
        chat.reads = reads
        if !chat.turns.isEmpty { ChatFiles.save(chat) }
        changed()
    }

    /// Attaches what can be read of `urls`; a sentence says what was left out.
    func attach(_ urls: [URL]) -> String? {
        let (files, problem) = ChatFile.attaching(urls.map(ChatFileReader.candidate), to: chat.files)
        setFiles(files)
        return problem
    }

    func setFiles(_ files: [ChatFile]) {
        guard chat.files != files else { return }
        chat.files = files
        if !chat.turns.isEmpty { ChatFiles.save(chat) }
        changed()
    }

    func belongs(to tab: UUID) { chat.tab = tab }

    /// Deleted: nothing under way writes it back.
    func discard() {
        closed = true
        if let run { AutopilotService.shared.stop(run) }
        run = nil
        task?.cancel()
        task = nil
        phase = .idle
    }
}

/// Where the answers come from: the person's installed tool, or in the scenarios words of our own.
@MainActor
enum ChatModel {
    static func stream(_ messages: [MaxChat.Message], pages: [MaxChat.Page], pictures: [MaxChat.Picture] = [], engine: MaxEngine,
                       choice: MaxModelChoice, apps: MaxChat.Apps? = nil) -> AsyncThrowingStream<MaxChat.Event, Error> {
        guard TidyTabsService.fakeModel else { return MaxCLI.shared.chat(messages, pages: pages, engine: engine, choice: choice, apps: apps, pictures: pictures) }
        // Deterministic, and it says what it was given: how many questions, and the pages with their text's length.
        let read = (pages.map { "\($0.title) (\($0.text.isEmpty ? "empty" : "read"))" } + pictures.map { "\($0.name) (seen)" }).joined(separator: ", ")
        let pieces = ["**Answer \(messages.filter { $0.role == .person }.count)** to ", messages.last?.text ?? "", ".\n\n- Pages: ", read.isEmpty ? "none" : read]
        return AsyncThrowingStream { continuation in
            let writing = Task {
                for app in apps?.ids ?? [] {
                    continuation.yield(.reading(app))
                    try? await Task.sleep(for: .milliseconds(120))
                    continuation.yield(.read(app))
                }
                for piece in pieces {
                    try? await Task.sleep(for: .milliseconds(120))
                    continuation.yield(.text(piece))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in writing.cancel() }
        }
    }

    /// The tool that answers, nil until the person picks one.
    static func engine(_ settings: AppSettings) -> MaxEngine? {
        if TidyTabsService.fakeModel { return .claude }
        return ChatEngine.pick(chosen: settings.maxChatEngine, max: settings.maxEngine, installed: Set(tools))
    }

    /// Whether any tool on this Mac could answer, picked or not: the command bar offers Ask.
    static var canAnswer: Bool { TidyTabsService.fakeModel || !tools.isEmpty }

    /// What can answer here: the installed tools first, then the services the person gave a key to or signed in to.
    static var tools: [MaxEngine] { MaxCLI.shared.available.filter { $0 != .appleIntelligence } }
}

/// Reads the text of open tabs for a chat, through the isolated world Ask on Page reads in. Never a page in an incognito
/// window, and nothing is loaded for it: a sleeping tab goes along by its name and address.
@MainActor
enum ChatPageReader {
    private static let patience: Double = 4

    static func read(_ tabs: [ChatPages.Tab]) async -> [MaxChat.Page] {
        var pages: [MaxChat.Page] = []
        for tab in tabs {
            guard !Task.isCancelled else { return [] }
            let read = await text(of: tab)
            pages.append(.init(title: read?.title ?? tab.title, url: read?.url ?? tab.url, text: read?.text ?? ""))
        }
        return pages
    }

    private static func text(of tab: ChatPages.Tab) async -> AskOnPagePrompt.Page? {
        // A note is a file of the person's own; it needs no tab awake.
        if let note = Note.id(fromURL: tab.url) { return .init(url: tab.url, title: tab.title, text: NoteFiles.load(note)) }
        guard let app = NSApp.delegate as? AppDelegate, !app.store.isIncognito(item: tab.id),
              let browser = app.mainWindows.lazy.compactMap({ $0.browsers.runtime(for: tab.id) }).first(where: { !$0.discarded })?.browser,
              browser.isCreated, !browser.isClosed, !browser.isIncognito else { return nil }
        let url = browser.currentURL
        guard AskOnPageContent.supportsURL(url) else { return nil }
        return await withCheckedContinuation { continuation in
            // A page that is busy may never answer: the question goes without its text.
            let answer = AnswerOnce<AskOnPagePrompt.Page?>(fallback: nil) { continuation.resume(returning: $0) }
            browser.evaluate(inIsolatedWorld: PageScript.world, params: BrowserManager.quoteEvaluation(AskOnPageContent.script)) { result, error in
                DispatchQueue.main.async { answer(error == nil ? AskOnPageContent.page(evaluation: result, expectedURL: url) : nil) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + patience) { answer(nil) }
        }
    }
}

/// Where chats live: one JSON file each. A chat gets its file with its first question, so one opened and closed leaves nothing.
/// Like notes they aren't synced between Macs yet.
@MainActor
enum ChatFiles {
    private static var folder: URL { AppPaths.supportDir.appendingPathComponent(Chat.folderName, isDirectory: true) }
    private static var sessions: [UUID: ChatSession] = [:]
    private static var stores: [UUID: JSONStore<Chat>] = [:]
    /// The chat opened beside each tab, the latest one written; read from the files once.
    private static var besideTab: [UUID: UUID]?

    private static func store(_ id: UUID) -> JSONStore<Chat> {
        if let store = stores[id] { return store }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = JSONStore<Chat>("\(Chat.folderName)/\(Chat.fileName(id))")
        stores[id] = store
        return store
    }

    /// The open chat a task was given in, also once it is over.
    static func session(of run: UUID) -> ChatSession? { sessions.values.first { $0.chat.turns.contains { $0.run == run } } }

    static func session(_ id: UUID) -> ChatSession {
        if let open = sessions[id] { return open }
        let exists = FileManager.default.fileExists(atPath: folder.appendingPathComponent(Chat.fileName(id)).path)
        let session = ChatSession(exists ? store(id).load(or: { Chat(id: id) }) : Chat(id: id))
        sessions[id] = session
        return session
    }

    /// Its last view went: the session goes too, unless an answer is under way or a question waits for a view.
    static func letGo(_ session: ChatSession) {
        guard !session.isWatched, !session.isAnswering, session.question == nil, !(session.chat.turns.isEmpty && !session.chat.files.isEmpty) else { return }
        sessions[session.chat.id] = nil
    }

    static func save(_ chat: Chat) {
        // At once: a question can cost money, and quitting must not lose its answer.
        store(chat.id).save(chat, delay: 0)
        if let tab = chat.tab, besideTab != nil { besideTab?[tab] = chat.id }
    }

    /// Every chat's file with when it was last written, the newest first.
    private static func dated() -> [(id: UUID, written: Date)] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return files.compactMap { url in
            Chat.id(fromFileName: url.lastPathComponent).map { ($0, (try? url.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast) }
        }.sorted { $0.1 > $1.1 }
    }

    private static func saved(_ id: UUID) -> Chat { sessions[id]?.chat ?? store(id).load(or: { Chat(id: id) }) }

    /// The latest chats, for the search menu.
    static func recent(limit: Int) -> [(id: UUID, title: String, written: Date)] {
        dated().prefix(limit).map { ($0.id, saved($0.id).title, $0.written) }
    }

    /// The chat that was opened beside `tab`, to go on with.
    static func chat(beside tab: UUID) -> UUID? {
        if besideTab == nil {
            var found: [UUID: UUID] = [:]
            for (id, _) in dated().reversed() { if let home = saved(id).tab { found[home] = id } }
            besideTab = found
        }
        return besideTab?[tab]
    }

    /// Delete Chat: the tabs showing it close, and its file goes to the Trash.
    static func delete(_ id: UUID, in sidebar: SidebarStore, close: (UUID) -> Void) {
        sessions[id]?.discard()
        let url = Chat.url(id)
        for tab in sidebar.allTabs() where tab.tab?.url == url { close(tab.id) }
        sessions[id] = nil
        stores[id] = nil
        besideTab = besideTab?.filter { $0.value != id }
        waitForPersistenceWrites()
        let file = folder.appendingPathComponent(Chat.fileName(id))
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { try FileManager.default.trashItem(at: file, resultingItemURL: nil) } catch {
            CraLog.note("chat not moved to the Trash: \(error.localizedDescription)")
        }
    }
}
