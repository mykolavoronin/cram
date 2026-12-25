import AppKit
import SwiftUI

/// A chat's page: the conversation in a column, and the field at its foot. In a pane beside a page it reads that page.
/// Cram's own, after Dia's chat; its look and motion are the mockup Elena chose on 25 Dec 2026.
@MainActor
final class ChatView: NSView {
    let session: ChatSession
    var onTitle: (String) -> Void = { _ in }
    var onAppearanceChange: () -> Void = {}
    var zoom: Double = 0 { didSet { if zoom != oldValue { rebuild() } } }
    private var scale: CGFloat { CGFloat(pow(1.2, zoom)) }

    private let scroll = NSScrollView()
    private let page = ChatPageView()
    let composer = ChatComposer()
    private let greeting = NSTextField(labelWithString: "")
    private var pills: [ChatPill] = []
    /// The rows under each other, with the turn each shows; a row with none is the answer on its way or what went wrong.
    private var rows: [(turn: UUID?, view: ChatRow)] = []
    private var answering: ChatAnswerRow?
    private var waiting: ChatWaitingRow?
    /// A task at work, its question in words, and the card in the field's place for any other question.
    private var working: ChatTaskRow?
    private var wondering: (ask: UUID, row: ChatProblemRow)?
    private var card: (ask: UUID, view: AutopilotAskCard)?
    private var title: String
    private var shownPages: String?
    private var shownIcons: [NSImage] = []
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    /// Reading along: the page follows the answer down until the person scrolls away.
    private var follows = true
    private var scrolling = false
    /// An opened chat stands at its end at once; only what comes after moves there.
    private var landed = false
    /// The space's colour, in the paper, the person's words, the dots and Send.
    private var accent = NSColor.controlAccentColor
    /// Where a question being asked leaves from, in this view: the field, or the command bar.
    private var sentFrom: NSRect?

    init(session: ChatSession) {
        self.session = session
        title = session.chat.title
        super.init(frame: .zero)
        wantsLayer = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = page
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        greeting.alignment = .center
        greeting.textColor = .labelColor
        greeting.lineBreakMode = .byWordWrapping
        greeting.maximumNumberOfLines = 3
        [scroll, greeting, composer].forEach(addSubview)
        composer.onSend = { [weak self] in self?.send($0) }
        composer.onStop = { [weak self] in self?.session.stop() }
        composer.onHeight = { [weak self] in self?.needsLayout = true }
        composer.onOpenPages = { [weak self] chip in self?.main?.showTabCard(from: chip) }
        composer.onDropPages = { [weak self] in self?.session.setReads(.nothing) }
        composer.onDropFiles = { [weak self] in self?.session.setFiles([]) }
        composer.onOpenFiles = { [weak self] chip in self?.showFiles(from: chip) }
        composer.onAttach = { [weak self] in self?.attach($0) }
        composer.makeMenu = { [weak self] in self?.makeMenu() ?? NSMenu() }
        session.watch(self)
        applyColors()
        rebuild()
        // A tool found, or a key or sign-in added: what the empty chat offers follows.
        observeChanges(for: self, of: { _ in ChatModel.tools }) { view, _ in view.refresh() }
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func focus() { window?.makeFirstResponder(card?.view ?? composer.field) }

    func leave() {
        link?.invalidate()
        link = nil
        NotificationCenter.default.removeObserver(self)
        session.unwatch(self)
    }

    // MARK: Its window

    private var main: MainWindowController? { window?.windowController as? MainWindowController }
    private var settings: AppSettings { (NSApp.delegate as? AppDelegate)?.store.settings ?? AppSettings() }

    /// The pages that go along with the next question.
    private var tabs: [ChatPages.Tab] { main?.chatPages(for: session.chat) ?? [] }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else {
            link?.invalidate()
            link = nil
            return
        }
        MaxCLI.shared.refresh()
        if let engine = ChatModel.engine(settings) { Task { await MaxCLI.shared.loadModels(engine) } }
        // A turn later the panes are laid out, and the page beside it is known.
        DispatchQueue.main.async { [weak self] in
            self?.refresh()
            self?.askWhatTheBarAsked()
        }
    }

    /// The question typed in the command bar flies in as it is asked; with no tool picked yet it waits in the field.
    private func askWhatTheBarAsked() {
        guard window != nil else { return }
        guard let question = session.question else {
            // A task given on its page (AutopilotStartView) is here already, and comes from the field it was written in.
            guard let from = session.flight, let row = rows.last(where: { $0.view is ChatQuestionRow })?.view as? ChatQuestionRow else { return }
            session.flight = nil
            layoutSubtreeIfNeeded()
            if let window { row.send(from: row.convert(window.convertFromScreen(from), from: nil)) }
            return
        }
        session.question = nil
        let from = session.flight
        session.flight = nil
        layoutSubtreeIfNeeded()
        if ChatModel.engine(settings) != nil {
            return ask(question, from: from.flatMap { from in window.map { convert($0.convertFromScreen(from), from: nil) } })
        }
        composer.text = question
        layoutSubtreeIfNeeded()
        if let from { ChatFlight.fly(question, from: from, to: composer) }
    }

    // MARK: Asking

    /// What is typed answers the task's question when it has one.
    private func send(_ text: String) {
        guard let open = session.ask, open.kind == .question else { return ask(text) }
        composer.text = ""
        follows = true
        AutopilotService.shared.answer(open.id, .words(text))
    }

    func ask(_ text: String, from: NSRect? = nil) {
        guard let engine = ChatModel.engine(settings) else {
            composer.text = text
            refresh()
            return
        }
        sentFrom = from ?? composer.frame
        defer { sentFrom = nil }
        guard session.ask(text, tabs: tabs, apps: main?.chatApps, engine: engine, settings: settings) else { return }
        composer.text = ""
        follows = true
    }

    private func retry() {
        // A task is done again as a task, with its questions.
        if let last = session.chat.turns.last(where: { $0.role == .person }), last.run != nil {
            follows = true
            main?.repeatTask(last.text, in: session)
            return
        }
        guard let engine = ChatModel.engine(settings) else { return }
        follows = true
        session.retry(tabs: tabs, apps: main?.chatApps, engine: engine, settings: settings)
    }

    private func pick(_ engine: MaxEngine) {
        (NSApp.delegate as? AppDelegate)?.store.settings.maxChatEngine = engine
        Task { await MaxCLI.shared.loadModels(engine) }
        refresh()
        focus()
        // What waited for a tool goes now.
        let waiting = composer.text
        if !waiting.allSatisfy(\.isWhitespace) { ask(waiting) }
    }

    // MARK: Showing the conversation

    func sessionChanged() {
        update(animated: true)
        if session.chat.title != title {
            title = session.chat.title
            onTitle(title)
        }
    }

    private func rebuild() {
        for row in rows { row.view.removeFromSuperview() }
        rows = []
        (answering, waiting, working, wondering) = (nil, nil, nil, nil)
        update(animated: false)
    }

    /// Brings the rows to what the session holds: a row for each turn, then the answer on its way.
    private func update(animated: Bool) {
        let turns = session.chat.turns
        // The answer being written becomes its turn's row, in place.
        if !session.isAnswering, let row = answering, let last = turns.last, last.role == .answer, !rows.contains(where: { $0.turn == last.id }),
           let at = rows.firstIndex(where: { $0.view === row }) {
            rows[at].turn = last.id
            wire(row, last)
            row.finish(last)
            answering = nil
        }
        let known = Set(turns.map(\.id))
        let ask = session.ask, asksInWords = ask?.kind == .question
        remove { row in
            if let turn = row.turn { return !known.contains(turn) }
            guard session.isAnswering else { return true }
            if session.run != nil { return row.view !== working && !(asksInWords && wondering?.ask == ask?.id && row.view === wondering?.row) }
            return session.incoming.isEmpty ? row.view !== waiting : row.view !== answering
        }
        if !session.isAnswering { answering = nil }
        if !session.isAnswering || !session.incoming.isEmpty || session.run != nil { waiting = nil }
        if session.run == nil { working = nil }
        if !asksInWords || wondering?.ask != ask?.id { wondering = nil }
        for turn in turns where !rows.contains(where: { $0.turn == turn.id }) {
            let view: ChatRow
            if turn.role == .person { view = ChatQuestionRow(turn, zoom: scale, accent: accent) } else {
                let answer = ChatAnswerRow(zoom: scale)
                wire(answer, turn)
                answer.finish(turn)
                view = answer
            }
            add(view, turn: turn.id, animated: animated)
        }
        if let id = session.run {
            showTask(id, ask)
        } else if session.isAnswering {
            if session.incoming.isEmpty {
                let row = waiting ?? {
                    let row = ChatWaitingRow(accent: accent)
                    waiting = row
                    add(row, turn: nil, animated: false)
                    return row
                }()
                row.show(app: session.app)
                if session.app == nil { row.line = switch session.phase {
                case .reading: L10n.tr("Reading…")
                case .thinking: L10n.tr("Thinking…")
                default: ""
                } }
            } else {
                let row = answering ?? {
                    let row = ChatAnswerRow(zoom: scale)
                    answering = row
                    add(row, turn: nil, animated: false)
                    return row
                }()
                row.apps = session.used
                row.show(session.incoming, flowing: true)
            }
        } else if turns.last?.role == .person || session.problem != nil {
            let row = ChatProblemRow(session.problem) { [weak self] in self?.retry() }
            add(row, turn: nil, animated: animated)
        }
        let newest = rows.last { $0.view is ChatAnswerRow }?.view
        for row in rows { (row.view as? ChatAnswerRow)?.isNewest = row.view === newest && !session.isAnswering }
        showCard(ask)
        refresh()
        run()
        if let start = sentFrom, let row = rows.last(where: { $0.view is ChatQuestionRow })?.view as? ChatQuestionRow, turns.last?.role == .person {
            sentFrom = nil
            layoutSubtreeIfNeeded()
            row.send(from: convert(start, to: row))
        }
    }

    /// The task's line with its steps and, for a question to be answered in words, the question.
    private func showTask(_ id: UUID, _ ask: AutopilotAsk?) {
        let service = AutopilotService.shared
        guard let now = service.library.run(id) else { return }
        let row = working ?? {
            let row = ChatTaskRow(zoom: scale, accent: accent)
            working = row
            add(row, turn: nil, animated: false)
            return row
        }()
        row.show(service.progress(of: now), steps: now.steps)
        guard let ask, ask.kind == .question, wondering == nil else { return }
        let question = ChatProblemRow(ask.detail, button: L10n.tr("Skip")) { service.answer(ask.id, .no) }
        wondering = (ask.id, question)
        add(question, turn: nil, animated: true)
    }

    /// A question to allow something takes the field's place, and gives it back with what was typed.
    private func showCard(_ ask: AutopilotAsk?) {
        let ask = ask?.kind == .question ? nil : ask
        guard card?.ask != ask?.id else { return }
        let responder = window?.firstResponder as? NSView
        let hadKeys = [composer, card?.view].contains { part in part.map { responder?.isDescendant(of: $0) == true } == true }
        card?.view.removeFromSuperview()
        card = nil
        composer.isHidden = ask != nil
        needsLayout = true
        if let ask {
            let view = AutopilotAskCard(ask, accent: accent)
            card = (ask.id, view)
            addSubview(view)
            layoutSubtreeIfNeeded()
            if window != nil { view.arrive() }
        }
        if hadKeys { focus() }
    }

    private func add(_ view: ChatRow, turn: UUID?, animated: Bool) {
        page.addSubview(view)
        rows.append((turn, view))
        view.onGrow = { [weak self, weak view] by in
            guard let self, let view else { return }
            follows = false
            layoutRows()
            guard !ReduceMotion.isOn, let at = rows.firstIndex(where: { $0.view === view }) else { return }
            for row in rows[(at + 1)...] {
                if let layer = row.view.layer { ChatRow.slide(layer, y: row.view.down(-by), Design.Motion.settle) }
            }
        }
        // A question that is sent makes its own way (ChatQuestionRow.send).
        if animated, window != nil, !(view is ChatQuestionRow && sentFrom != nil) { view.arrive() }
    }

    private func remove(where gone: ((turn: UUID?, view: ChatRow)) -> Bool) {
        rows.removeAll { row in
            guard gone(row) else { return false }
            row.view.leave()
            return true
        }
    }

    private func wire(_ row: ChatAnswerRow, _ turn: Chat.Turn) {
        row.onCopy = {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(turn.text, forType: .string)
        }
        row.onKeep = { [weak self] in self?.main?.keepAsNote(turn.text) }
        row.onRetry = { [weak self] in self?.retry() }
    }

    /// The window's tabs changed: the page beside the chat may be another one now.
    func refreshPages() {
        let tabs = tabs
        guard ChatPages.label(tabs) != shownPages || icons(tabs) != shownIcons else { return }
        refresh()
    }

    /// The icons of the first few pages that go along, for the chip.
    private func icons(_ tabs: [ChatPages.Tab]) -> [NSImage] { tabs.prefix(TabPill.icons).compactMap { TabIcons.icon($0.id) } }

    /// Everything that depends on the page beside the chat and on the tools: the chip, the greeting and what it offers.
    func refresh() {
        let tabs = tabs, engine = ChatModel.engine(settings)
        let accent = main.map { NSColor(hex: $0.focusedSpace.theme.accentSource(systemDark: SystemAppearance.shared.isDark)) } ?? .controlAccentColor
        if accent != self.accent {
            self.accent = accent
            for row in rows { row.view.accent = accent }
            applyColors()
            onAppearanceChange()
        }
        shownPages = ChatPages.label(tabs)
        shownIcons = icons(tabs)
        composer.show(files: session.chat.files)
        // A question in words is answered in the field, so its button sends; Stop is back once it is answered.
        let asksInWords = session.ask?.kind == .question
        composer.show(pages: shownPages, icons: shownIcons, answering: session.isAnswering && !asksInWords,
                      placeholder: asksInWords ? L10n.tr("Your answer") : tabs.count == 1 ? L10n.tr("Ask about this page…") : L10n.tr("Ask anything…"), accent: accent)
        let offers: [(String, () -> Void)]
        if !rows.isEmpty {
            offers = []
        } else if engine != nil {
            greeting.stringValue = tabs.isEmpty ? L10n.tr("What’s on your mind?") : L10n.tr("Ask about what you’re reading")
            offers = ChatPages.suggestions(session.chat.reads, pages: tabs.count).map { text in (text, { [weak self] in self?.offer(text) }) }
        } else {
            let tools = ChatModel.tools
            greeting.stringValue = tools.isEmpty ? L10n.tr("Install Claude Code, Codex or Gemini CLI, or add a key in Settings ▸ Max, to chat here.") : L10n.tr("Which of your AI tools should answer?")
            offers = tools.map { tool in (tool.title, { [weak self] in self?.pick(tool) }) }
        }
        greeting.isHidden = !rows.isEmpty
        if pills.map(\.title) != offers.map(\.0) {
            pills.forEach { $0.removeFromSuperview() }
            pills = offers.map { ChatPill($0.0, action: $0.1) }
            pills.forEach { addSubview($0, positioned: .below, relativeTo: composer) }
        }
        needsLayout = true
    }

    /// An offer about the page is a whole question; without a page it is the start of one.
    private func offer(_ text: String) {
        if tabs.isEmpty {
            composer.text = text + " "
            focus()
        } else {
            ask(text)
        }
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        let inset = ChatLook.inset(width: bounds.width), width = max(0, bounds.width - 2 * inset)
        let height = min(composer.height(width: width), max(0, bounds.height - 2 * ChatLook.fieldBottom))
        composer.frame = NSRect(x: inset, y: bounds.height - ChatLook.fieldBottom - height, width: width, height: height)
        if let view = card?.view {
            let tall = view.height(width: width)
            view.frame = NSRect(x: inset, y: bounds.height - ChatLook.fieldBottom - tall, width: width, height: tall)
        }
        scroll.frame = bounds
        layoutRows()
        greeting.font = .systemFont(ofSize: ChatLook.greeting * scale, weight: .semibold)
        layoutGreeting(inset: inset, width: width)
    }

    private func layoutGreeting(inset: CGFloat, width: CGFloat) {
        guard !greeting.isHidden else { return }
        // Pills in centred lines, as many to a line as fit.
        var lines: [[ChatPill]] = [], used: CGFloat = 0
        for pill in pills {
            let w = min(width, pill.width)
            if lines.isEmpty || used + ChatLook.pillGap + w > width { lines.append([pill]); used = w } else {
                lines[lines.count - 1].append(pill)
                used += ChatLook.pillGap + w
            }
        }
        let pillsHeight = CGFloat(lines.count) * (ChatLook.pillHeight + ChatLook.pillGap)
        let text = greeting.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height
        var y = max(ChatLook.topInset, (composer.frame.minY - text - ChatLook.turnGap - pillsHeight) / 2)
        greeting.frame = NSRect(x: inset, y: y, width: width, height: text)
        y += text + ChatLook.turnGap
        for line in lines {
            let widths = line.map { min(width, $0.width) }
            var x = inset + (width - widths.reduce(0, +) - CGFloat(line.count - 1) * ChatLook.pillGap) / 2
            for (pill, w) in zip(line, widths) {
                pill.frame = NSRect(x: x, y: y, width: w, height: ChatLook.pillHeight)
                x += w + ChatLook.pillGap
            }
            y += ChatLook.pillHeight + ChatLook.pillGap
        }
    }

    private func layoutRows() {
        let width = scroll.contentView.bounds.width, inset = ChatLook.inset(width: width) + ChatLook.textInset, column = max(0, width - 2 * inset)
        var y = ChatLook.topInset
        for (n, row) in rows.enumerated() {
            if n > 0 { y += row.view is ChatQuestionRow ? ChatLook.turnGap : ChatLook.answerGap }
            let height = row.view.height(width: column)
            let frame = NSRect(x: inset, y: y, width: column, height: height)
            if row.view.frame != frame { row.view.frame = frame }
            y += height
        }
        // The last words clear the field.
        y += ChatLook.turnGap + (bounds.height - (card?.view.frame.minY ?? composer.frame.minY))
        let size = NSSize(width: width, height: max(scroll.contentView.bounds.height, y))
        if page.frame.size != size {
            let end = follows && !scrolling
            scrolling = true
            page.setFrameSize(size)
            scrolling = false
            if end { run() }
        }
    }

    // MARK: Following the answer

    private var endY: CGFloat { max(0, page.frame.height - scroll.contentView.bounds.height) }

    @objc private func scrolled() {
        guard !scrolling else { return }
        follows = endY - scroll.contentView.bounds.minY < ChatLook.following
    }

    private func run() {
        guard window != nil, link == nil else { return }
        let l = displayLink(target: self, selector: #selector(step))
        l.add(to: .main, forMode: .common)
        lastFrame = CACurrentMediaTime()
        link = l
    }

    @objc private func step() {
        let now = CACurrentMediaTime(), elapsed = now - lastFrame
        lastFrame = now
        var moving = false
        for case let row as ChatAnswerRow in rows.map(\.view) where row.text.isRevealing {
            moving = true
            if row.text.step(elapsed) { layoutRows() }
        }
        let y = scroll.contentView.bounds.minY
        if follows, abs(endY - y) > 0.5 {
            moving = true
            let to = ReduceMotion.isOn || !landed ? endY : ChatLook.follow(from: y, to: endY, elapsed: elapsed)
            scrolling = true
            scroll.contentView.scroll(to: NSPoint(x: 0, y: to))
            scroll.reflectScrolledClipView(scroll.contentView)
            scrolling = false
        }
        landed = true
        // New words or a new row start it again.
        if !moving {
            link?.invalidate()
            link = nil
        }
    }

    // MARK: Colours

    /// The page's ground, which the toolbar over it takes too.
    var paper: String { Color(nsColor: ChatInk.ground(accent)).hexString }

    private func applyColors() { layer?.backgroundColor = ChatInk.ground(accent).cgColor }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
        onAppearanceChange()
    }

    // MARK: Files

    private func attach(_ urls: [URL]) {
        if let problem = session.attach(urls) { main?.showToast(problem) }
        focus()
    }

    private func pickFiles() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = L10n.tr("Attach")
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK { self?.attach(panel.urls) }
        }
    }

    /// The files' chip pressed: each by name, to look at or to take off.
    private func showFiles(from chip: NSView) {
        let menu = NSMenu()
        for file in session.chat.files {
            let item = menu.addItem(withTitle: file.name, action: nil, keyEquivalent: ""), more = NSMenu()
            let icon = NSWorkspace.shared.icon(forFile: file.path)
            icon.size = NSSize(width: TabPill.card, height: TabPill.card)
            item.image = icon
            MenuItems.add(more, L10n.tr("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.path)]) }
            MenuItems.add(more, L10n.tr("Remove")) { [weak self] in
                guard let session = self?.session else { return }
                session.setFiles(session.chat.files.filter { $0.id != file.id })
            }
            item.submenu = more
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: chip.bounds.maxY + ChatLook.buttonGap), in: chip)
    }

    // MARK: The + menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu(), chat = session.chat
        menu.addItem(.sectionHeader(title: L10n.tr("Read")))
        for (reads, name, symbol) in [(Chat.Reads.page, L10n.tr("This Tab"), "doc.text"), (.allTabs, L10n.tr("All Open Tabs"), "square.stack"),
                                      (.nothing, L10n.tr("No Pages"), "nosign")] {
            MenuItems.add(menu, name, on: chat.reads == reads, image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)) { [weak self] in
                self?.session.setReads(reads)
            }
        }
        menu.addItem(.separator())
        MenuItems.add(menu, L10n.tr("Attach Files…"), image: NSImage(systemSymbolName: "paperclip", accessibilityDescription: nil)) { [weak self] in self?.pickFiles() }
        menu.addItem(.separator())
        addModels(to: menu)
        menu.addItem(.separator())
        MenuItems.add(menu, L10n.tr("Connect Your Apps…"), image: NSImage(systemSymbolName: ConnectPage.symbol, accessibilityDescription: nil)) { [weak self] in
            self?.main?.openConnectPage()
        }
        MenuItems.add(menu, L10n.tr("New Chat"), enabled: !chat.turns.isEmpty,
                      image: NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: nil)) { [weak self] in
            guard let self else { return }
            main?.newChat(inPlaceOf: session.chat)
        }
        return menu
    }

    private func addModels(to menu: NSMenu) {
        guard let app = NSApp.delegate as? AppDelegate else { return }
        let settings = app.store.settings, cli = MaxCLI.shared
        let current = ChatModel.engine(settings), tools = ChatModel.tools
        guard !tools.isEmpty else { return addAccounts(to: menu) }
        let models = NSMenu(), older = NSMenu()
        for tool in tools {
            // The next time the menu opens it lists what the tool has now.
            Task { await cli.loadModels(tool) }
            let choice = settings.maxChatModels[tool.rawValue] ?? .init(), list = cli.models[tool] ?? []
            let picked = tool == current ? choice.model(in: list) : nil
            guard !list.isEmpty else {
                MenuItems.add(models, tool.title, on: tool == current) { app.store.settings.maxChatEngine = tool }
                continue
            }
            models.addItem(.sectionHeader(title: tool.title))
            for model in list {
                let item = MenuItems.add(model.isOlder ? older : models, model.title, on: model == picked) {
                    app.store.settings.maxChatEngine = tool
                    app.store.settings.maxChatModels[tool.rawValue] = choice.picking(model)
                }
                item.toolTip = model.detail.isEmpty ? nil : model.detail
            }
        }
        if !older.items.isEmpty {
            models.addItem(.separator())
            models.addItem(withTitle: L10n.tr("Older Models"), action: nil, keyEquivalent: "").submenu = older
        }
        if current == .chatGPT {
            // OpenAI asks for these words where its plan pays for the answers.
            models.addItem(.separator())
            MenuItems.add(models, L10n.tr("Using ChatGPT plan")) { [weak self] in
                guard let main = self?.main else { return }
                _ = main.store.createTab(url: ChatGPTSignIn.usagePage, title: "ChatGPT", select: true, window: main.windowID)
                main.refresh()
            }
        }
        models.addItem(.separator())
        addAccounts(to: models)
        let item = menu.addItem(withTitle: L10n.tr("Model"), action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "cpu", accessibilityDescription: nil)
        item.submenu = models
        guard let current else { return }
        let choice = settings.maxChatModels[current.rawValue] ?? .init()
        guard let model = choice.model(in: cli.models[current] ?? []), !model.efforts.isEmpty else { return }
        let thinking = NSMenu()
        func set(_ effort: String?) {
            var new = choice
            new.effort = effort
            app.store.settings.maxChatModels[current.rawValue] = new
        }
        MenuItems.add(thinking, L10n.tr("Automatic"), on: choice.effort == nil) { set(nil) }
        for effort in model.efforts { MenuItems.add(thinking, ChatLook.effort(effort), on: choice.effort == effort) { set(effort) } }
        let row = menu.addItem(withTitle: L10n.tr("Thinking"), action: nil, keyEquivalent: "")
        row.image = NSImage(systemSymbolName: "brain", accessibilityDescription: nil)
        row.submenu = thinking
    }

    /// The sheet of Settings ▸ Max, over the chat's window.
    private func addAccounts(to menu: NSMenu) {
        MenuItems.add(menu, L10n.tr("Add an AI Account…"), image: NSImage(systemSymbolName: "key", accessibilityDescription: nil)) { [weak self] in
            guard let self, let window else { return }
            let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
            sheet.isReleasedWhenClosed = false
            sheet.contentViewController = NSHostingController(rootView: AIAccountsView(open: { [weak self] address in
                guard let main = self?.main else { return }
                _ = main.store.createTab(url: address, title: address, select: true, window: main.windowID)
                main.refresh()
            }, close: { [weak window, weak sheet] in
                if let sheet { window?.endSheet(sheet) }
            }))
            window.beginSheet(sheet)
        }
    }

    // MARK: Scenarios

    /// `ask:<text>` as typed and sent, `stop`, `reads:page|allTabs|nothing`, `menu` (its rows); then what the page holds.
    func debug(_ step: String) -> String {
        if step.hasPrefix("ask:") { composer.text = String(step.dropFirst(4)); composer.submit() }
        if step == "stop" { session.stop() }
        if step.hasPrefix("reads:"), let reads = Chat.Reads(rawValue: String(step.dropFirst(6))) { session.setReads(reads) }
        // `task`: the task in the chat, its card and its steps; `steps`: the newest line over an answer pressed.
        let line = working?.steps ?? rows.compactMap { ($0.view as? ChatAnswerRow)?.worked }.last
        if step == "steps" { line?.toggle() }
        if step == "task" || step == "steps" {
            return "card=\(card == nil ? 0 : 1) field=\(composer.isHidden ? 0 : 1) asks=\(wondering == nil ? 0 : 1) busy=\(session.isAnswering) steps=\(line?.count ?? 0) open=\(line?.isOpen == true ? 1 : 0)"
        }
        if step.hasPrefix("type:") { composer.text = String(step.dropFirst(5)) }
        if step == "words" {
            layoutSubtreeIfNeeded()
            var labels: [NSTextField] = [], views: [NSView] = [self]
            while let view = views.popLast() {
                guard !view.isHidden else { continue }
                if let label = view as? NSTextField, !label.stringValue.isEmpty { labels.append(label) }
                views += view.subviews
            }
            let cut = labels.filter { $0.isCut && (($0.superview as? ChatPageChip)?.width ?? 0) < ChatPageChip.widest }
            return "pills=\(pills.count) labels=\(labels.count) cut=\(cut.map(\.stringValue).joined(separator: "|"))"
        }
        if step == "menu" { return makeMenu().items.map { $0.isSeparatorItem ? "-" : $0.title }.joined(separator: "|") }
        let read = session.chat.turns.last?.apps.map(\.rawValue).joined(separator: ",") ?? ""
        if step.hasPrefix("attach:") { attach([URL(fileURLWithPath: String(step.dropFirst(7)))]) }
        if step == "files" || step.hasPrefix("attach:") { return "files=\(session.chat.files.map(\.name).joined(separator: ","))" }
        if step == "apps" { return "read=\(read)" }
        let turns = session.chat.turns.map { ($0.role == .person ? "Q:" : "A:") + $0.text.replacingOccurrences(of: "\n", with: "/") }
        return "title=\(title) reads=\(ChatPages.label(tabs) ?? "-") busy=\(session.isAnswering) typed=\(composer.text) turns=\(turns.joined(separator: "|"))"
    }
}

/// The conversation's column, y down.
@MainActor
private final class ChatPageView: NSView {
    override var isFlipped: Bool { true }
}

/// Words with one button under them: why a question has no whole answer, with Try Again, or what a task wants to know.
@MainActor
final class ChatProblemRow: ChatRow {
    private let label = NSTextField(wrappingLabelWithString: "")
    private let again: ChatPill

    init(_ problem: String?, button: String = L10n.tr("Try Again"), press: @escaping () -> Void) {
        again = ChatPill(button, action: press)
        super.init()
        label.stringValue = problem ?? L10n.tr("Stopped")
        label.font = .systemFont(ofSize: Design.TypeSize.body)
        label.textColor = .secondaryLabelColor
        label.isSelectable = true
        addSubview(label)
        addSubview(again)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func labelHeight(_ width: CGFloat) -> CGFloat {
        ceil(label.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    override func height(width: CGFloat) -> CGFloat { labelHeight(width) + ChatLook.problemGap + ChatLook.pillHeight }

    override func layout() {
        super.layout()
        let height = labelHeight(bounds.width)
        label.frame = NSRect(x: 0, y: 0, width: bounds.width, height: height)
        again.frame = NSRect(x: 0, y: height + ChatLook.problemGap, width: again.width, height: ChatLook.pillHeight)
    }
}
