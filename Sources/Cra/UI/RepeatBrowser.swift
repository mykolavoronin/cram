import AppKit
import CraEngine
import SwiftUI

/// A repeating task's page (Cram's own): its latest result in a pinned tab, as an easel's canvas is (EaselBrowser). The address is
/// `repeat://<schedule id>` (RepeatTab); the task and its results are in autopilot.json. `repeat://new` and `repeat://new-task` are
/// the pages to write one on (AutopilotStartView).
final class RepeatBrowser: CraBrowser, NativePage {
    nonisolated func owns(_ url: String) -> Bool { url == address }

    private let page: RepeatPageView
    private let address: String
    private var closed = false

    override init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?, incognito: Bool, profilePath: String?) {
        address = url ?? ""
        let shown = url.flatMap(RepeatTab.page(fromURL:)) ?? .newRepeat
        page = MainActor.assumeIsolated { RepeatPageView(frame: frame, page: shown) }
        super.init()
        self.delegate = delegate
        MainActor.assumeIsolated {
            page.onTitle = { [weak self] title in
                guard let self else { return }
                self.delegate?.browser(self, didChangeTitle: title)
            }
            page.onAppearanceChange = { [weak self] in self?.probeBackgroundColor() }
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

    /// The page a task is written on, nil on a task's own.
    var startView: AutopilotStartView? { MainActor.assumeIsolated { page.start } }

    override var containerView: NSView { page }
    override func zoomLevel() -> Double { 0 }
    override func setZoomLevel(_ level: Double) {}
    override var hostWindow: NSWindow? { nil }
    override var currentURL: String { address }
    override var currentTitle: String { MainActor.assumeIsolated { page.title } }
    override var isLoading: Bool { false }
    override var hasCommittedLoad: Bool { true }
    override var canGoBack: Bool { false }
    override var canGoForward: Bool { false }
    override var isCreated: Bool { !closed }
    override var isClosed: Bool { closed }
    override var hasDevTools: Bool { false }

    /// Another address typed into its tab goes to a page of its own, as an easel's does.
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
        MainActor.assumeIsolated {
            guard focused else { return }
            page.readIfSeen()
            page.start?.focus()
        }
    }
    override func probeBackgroundColor() {
        let paper = MainActor.assumeIsolated { page.paper }
        delegate?.browser?(self, didReportBackgroundColor: paper)
        delegate?.browser(self, didReportThemeColor: paper)
    }
    override func executeJavaScript(_ script: String) {}
    override func evaluate(inIsolatedWorld world: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "a repeating task has no page") }
    }
    override func sendDevToolsMethod(_ method: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "\(method): a repeating task has no page") }
    }
    override func sslStatus() -> CraSSLStatus? { nil }
    override func print() {}
    override func notifyMoveOrResizeStarted() {}

    override func close() {
        guard !closed else { return }
        closed = true
        MainActor.assumeIsolated {
            page.start?.leave()
            page.removeFromSuperview()
        }
        DispatchQueue.main.async { [self] in delegate?.browserDidClose(self) }
    }
}

extension RepeatBrowser {
    /// A repeating task's address gets its page, any other what it had (EaselBrowser.register, called first).
    static func register() {
        let isOther = PageEngines.isNativePage, other = PageEngines.nativePage
        PageEngines.isNativePage = { RepeatTab.page(fromURL: $0) != nil || isOther?($0) ?? false }
        PageEngines.nativePage = { frame, url, delegate, incognito, profilePath in
            guard RepeatTab.page(fromURL: url) != nil else { return other?(frame, url, delegate, incognito, profilePath) }
            return RepeatBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        }
    }
}

/// The page's view. It marks the results read once the person has them in front.
@MainActor
final class RepeatPageView: NSView {
    private let schedule: UUID?
    private let page: RepeatTab.Page
    let start: AutopilotStartView?
    private var active: NSObjectProtocol?
    var onTitle: (String) -> Void = { _ in }
    var onAppearanceChange: () -> Void = {}

    init(frame: NSRect, page: RepeatTab.Page) {
        self.page = page
        if case .task(let id) = page { (schedule, start) = (id, nil) } else { (schedule, start) = (nil, AutopilotStartView(repeats: page == .newRepeat)) }
        super.init(frame: frame)
        wantsLayer = true
        autoresizesSubviews = true
        let content: NSView
        if let schedule {
            let host = NSHostingView(rootView: RepeatPage(schedule: schedule, onTitle: { [weak self] in self?.onTitle($0) },
                                                          onNews: { [weak self] in self?.readIfSeen() }))
            host.sizingOptions = []
            content = host
        } else if let start {
            content = start
        } else { return }
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        active = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.readIfSeen() }
        }
        applyColors()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { if let active { NotificationCenter.default.removeObserver(active) } }

    var title: String {
        switch page {
        case .task: AutopilotService.shared.library.schedule(schedule)?.name ?? L10n.tr("Repeating task")
        case .newRepeat: RepeatTab.newRepeatTitle
        case .newTask: RepeatTab.newTaskTitle
        }
    }

    /// A chat's and a note's paper.
    var paper: String { NoteEditorView.paper }
    private func applyColors() { layer?.backgroundColor = NSColor(hex: paper).cgColor }

    func readIfSeen() {
        guard let schedule, AutopilotDebug.isActive, window?.isVisible == true, !isHiddenOrHasHiddenAncestor else { return }
        AutopilotService.shared.readAll(of: schedule)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Not while the tab is being put in place: reading changes the sidebar.
        DispatchQueue.main.async { [weak self] in self?.readIfSeen() }
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        DispatchQueue.main.async { [weak self] in self?.readIfSeen() }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
        onAppearanceChange()
    }
}

private struct RepeatPage: View {
    let schedule: UUID
    let onTitle: (String) -> Void
    let onNews: () -> Void
    @State private var opened: UUID?
    private var service: AutopilotService { .shared }
    private var app: AppDelegate? { NSApp.delegate as? AppDelegate }

    var body: some View {
        ScrollView(.vertical) {
            Group {
                if let task = service.library.schedule(schedule) { content(task) } else { gone }
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(.horizontal, 40).padding(.vertical, 56)
            .frame(maxWidth: .infinity)
        }
        .environment(\.openURL, OpenURLAction { url in
            // The answer is a model's text about web pages, so only a web page opens from it, in a tab.
            if AutopilotPolicy.canStart(on: url.absoluteString) { _ = app?.store.createTab(url: url.absoluteString) }
            return .handled
        })
    }

    private var gone: some View {
        Text(L10n.tr("This task repeats on another Mac, or was removed.")).font(.system(size: Design.TypeSize.body)).foregroundStyle(.secondary)
    }

    @ViewBuilder private func content(_ task: AutopilotSchedule) -> some View {
        let runs = service.library.runs(of: schedule)
        let running = runs.last { $0.outcome == nil }
        let latest = service.library.latest(of: schedule)
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Label(AutopilotWords.when(task), systemImage: task.template?.symbol ?? RepeatTab.symbol)
                    .font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                Text(task.name).font(.system(size: Design.TypeSize.dialogTitle, weight: .semibold)).textSelection(.enabled)
            }
            if let running { progress(running) }
            if let latest { result(latest) } else if running == nil {
                Text(L10n.tr("Nothing yet. The first answer will be here, and this tab shows a dot when it is."))
                    .font(.system(size: Design.TypeSize.body)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            buttons(task, isRunning: running != nil)
            let earlier = runs.filter { $0.outcome != nil && $0.id != latest?.id }.reversed()
            if !earlier.isEmpty { list(Array(earlier)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { onTitle(task.name) }
        .onChange(of: task.name) { _, name in onTitle(name) }
        .onChange(of: latest?.id) { _, _ in onNews() }
    }

    private func progress(_ run: AutopilotRun) -> some View {
        let now = service.progress(of: run)
        return HStack(alignment: .top, spacing: 8) {
            if now.phase == .asking { Image(systemName: "questionmark.circle.fill").foregroundStyle(Color.accentColor) } else {
                ProgressView().controlSize(.small)
            }
            Text(now.line).font(.system(size: Design.TypeSize.body)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if now.phase == .asking { Button(L10n.tr("Answer…")) { AutopilotWindow.shared.show(run: run.id) } }
            Button(L10n.tr("Stop")) { service.stop(run.id) }
        }
        .controlSize(.small)
    }

    private func result(_ run: AutopilotRun) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ended(run)).font(.system(size: Design.TypeSize.caption)).foregroundStyle(run.outcome == .done ? Color.secondary : .orange)
            answer(run)
        }
    }

    private func ended(_ run: AutopilotRun) -> String {
        let when = AutopilotWords.date(run.endedAt ?? run.startedAt)
        return run.outcome == .done ? when : "\(when) · \(AutopilotWords.outcome(run.outcome ?? .failed))"
    }

    private func answer(_ run: AutopilotRun) -> some View {
        let words = [run.problem.map(AutopilotWords.problem), run.answer.isEmpty ? nil : run.answer].compactMap { $0 }.joined(separator: "\n\n")
        let styled = (try? AttributedString(markdown: words, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(words)
        return Text(styled).font(.system(size: Design.TypeSize.rowTitle)).lineSpacing(3).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func buttons(_ task: AutopilotSchedule, isRunning: Bool) -> some View {
        HStack(spacing: 8) {
            Button(L10n.tr("Run Now")) { service.runNow(task.id) }.disabled(isRunning)
            Button(L10n.tr("Edit")) { AutopilotWindow.shared.edit(AutopilotScheduleDraft(task)) }
            if task.isOn { Button(L10n.tr("Pause")) { service.turn(task.id, on: false) } } else {
                Button(L10n.tr("Resume")) { service.turn(task.id, on: true) }
            }
            Button(L10n.tr("Stop Repeating")) { app?.removeRepeat(task.id) }
        }
        .controlSize(.small)
    }

    private func list(_ runs: [AutopilotRun]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(L10n.tr("Earlier")).font(.system(size: Design.TypeSize.caption, weight: .semibold)).foregroundStyle(.secondary)
            ForEach(runs) { run in
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        withAnimation(ReduceMotion.isOn ? nil : .snappy(duration: Design.Motion.sidebarSlide)) { opened = opened == run.id ? nil : run.id }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(ended(run)).foregroundStyle(.secondary)
                            Text(run.summary).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: Design.TypeSize.body))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if opened == run.id { answer(run) }
                }
            }
        }
    }
}
