import AppKit

/// Autopilot as the app runs it: real tabs (`AutopilotPages`), the picked AI tool (`MaxCLI`), and a person asked in a dialog
/// or a notification. The harness (scripts/test-autopilot.sh) builds `AutopilotService` with its own.
extension AutopilotService {
    private static let pages = AutopilotPages()

    static let shared: AutopilotService = {
        let service = AutopilotService(
            clock: LiveScheduler.shared, browser: pages,
            model: { instructions, prompt in
                if TidyTabsService.fakeModel { return try AutopilotScript.answer(prompt) }
                return try await MaxCLI.shared.ask(AutopilotAction.self, instructions: instructions, prompt: prompt,
                                                   schema: AutopilotAction.schema, depth: .thorough)
            },
            reader: { instructions, prompt in
                try await MaxCLI.shared.ask(AutopilotRequest.self, instructions: instructions, prompt: prompt, schema: AutopilotRequest.schema)
            },
            enabled: { (NSApp.delegate as? AppDelegate)?.store.settings.autopilot == true },
            obstacle: { TidyTabsService.fakeModel || MaxCLI.shared.isOn && MaxCLI.shared.isReady ? nil : .noTool },
            toolProblem: { MaxMasterSwitch.problem(MaxCLI.shared.engine, $0 as? MaxCLIError) ?? "" })
        pages.stop = { [weak service] in service?.stop($0) }
        return service
    }()

    /// A task can start: the switch is on and a tool is there to run it.
    var isReady: Bool { isOn && (TidyTabsService.fakeModel || MaxCLI.shared.isOn && MaxCLI.shared.isReady) }
}

extension AppDelegate {
    /// At launch, after Notify Me set the notification center up.
    func startAutopilot() {
        let service = AutopilotService.shared
        service.isShown = { [weak self] id in
            guard let store = self?.store else { return true }
            return store.allTabs().contains { $0.tab?.url == RepeatTab.url(id) && !store.isIncognito(item: $0.id) }
        }
        service.paused = { [weak self] in self?.main?.showToast(L10n.tr("“\($0.name)” no longer repeats")) }
        service.asked = { [weak self] in self?.show($0) }
        service.settled = { AutopilotQuestion.shared.settled($0) }
        service.ended = { [weak self] in self?.tell($0, interactive: $1) }
        store.autopilotChanged = { on in if on { service.tick() } else { service.stopAll() } }
        SuggestionEngine.savedPrompts = { service.isOn ? service.library.prompts : [] }
        for name in [Notification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { AutopilotService.shared.retime() }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AutopilotService.shared.tick() }
        }
        service.start()
    }

    /// Keeps the repeating task and pins its tab, unless it has one. Returns the tab. This is the way to add one: a task without
    /// a tab is paused.
    @discardableResult
    func pinRepeat(_ schedule: AutopilotSchedule, select: Bool = false) -> UUID? {
        guard AutopilotService.shared.keep(schedule) else { return nil }
        let url = RepeatTab.url(schedule.id)
        if let tab = store.allTabs().first(where: { $0.tab?.url == url && !store.isIncognito(item: $0.id) }) { return tab.id }
        let wanted = schedule.spaceID.flatMap { store.space($0) == nil || store.isIncognito(space: $0) ? nil : $0 }
        return store.createTab(url: url, title: schedule.name, in: wanted ?? store.focusedSpaceID(window: store.lastNormalWindowID),
                               pinned: true, select: select, window: store.lastNormalWindowID).id
    }

    /// The task ends for good and its tab goes. What it found stays among the results.
    func removeRepeat(_ id: UUID) {
        AutopilotService.shared.removeSchedule(id)
        for tab in store.allTabs() where tab.tab?.url == RepeatTab.url(id) { store.archiveTab(tab.id, reason: .manual) }
    }

    /// Whether the person is in Cram, looking at a browser window.
    private var isLookedAt: Bool { NSApp.isActive && main?.window?.isVisible == true }

    private func show(_ ask: AutopilotAsk) {
        if !ask.isInteractive || !NSApp.isActive {
            PageWatchNotifier.postAutopilot(run: ask.run, title: ask.title, body: ask.detail)
        }
        guard ask.isInteractive else {
            if isLookedAt { main.showToast(ask.title) { AutopilotWindow.shared.show(run: ask.run) } }
            return
        }
        // Signing in needs the page, which a sheet would cover.
        let window = ask.tab.flatMap { tab in mainWindows.first { !$0.isIncognito && $0.selectedTabID == tab } } ?? main
        guard ask.kind != .signIn, let parent = window?.window, parent.isVisible else {
            AutopilotWindow.shared.show(run: ask.run)
            return
        }
        AutopilotQuestion.shared.present(ask, over: parent)
    }

    private func tell(_ run: AutopilotRun, interactive: Bool) {
        AutopilotDebug.ended.append(run)
        let said = run.outcome == .done ? run.summary : "\(AutopilotWords.outcome(run.outcome ?? .failed)). \(run.summary)"
        if run.outcome?.isToldAbout == true, !interactive || !NSApp.isActive {
            PageWatchNotifier.postAutopilot(run: run.id, title: run.title, body: said)
        }
        guard isLookedAt else { return }
        // They saw it end: no dot for it afterwards.
        if interactive, let tab = AutopilotService.shared.tab(of: run.id), main.selectedTabID == tab { AutopilotService.shared.read(run.id) }
        if run.outcome == .stopped {
            if interactive { main.showToast(L10n.tr("Autopilot stopped")) }
        } else {
            main.showToast("\(run.title): \(said)") { AutopilotWindow.shared.show(run: run.id) }
        }
    }

    /// Settings ▸ Max with Autopilot's row lit: it is off, or no AI tool is picked.
    func showAutopilotSettings() {
        showSettingsWindow()
        settingsController?.showAutopilot()
    }
}

/// The dialog over the window for a question of a run the person started just now. Return allows nothing: a dialog can come up
/// while they type.
@MainActor
final class AutopilotQuestion {
    static let shared = AutopilotQuestion()
    private var open: (ask: UUID, dialog: AppDialog)?

    func present(_ ask: AutopilotAsk, over window: NSWindow) {
        let others = ask.kind == .step(others: true)
        let dialog: AppDialog
        let answers: [AutopilotAnswer]
        if ask.kind == .question {
            dialog = AppDialog(title: ask.title, message: ask.detail, actions: [DialogAction(L10n.tr("Answer")), DialogAction(L10n.tr("Skip"), role: .cancel)],
                               input: "", placeholder: L10n.tr("Your answer"), requiresInput: true)
            answers = [.words(""), .no]
        } else {
            let allow = DialogAction(L10n.tr("Allow")), deny = DialogAction(L10n.tr("Don’t Allow"), role: .cancel)
            dialog = AppDialog(title: ask.title, message: ask.detail,
                               actions: others ? [allow, DialogAction(L10n.tr("Allow Others Here"), role: .secondary), deny] : [allow, deny], needsClick: true)
            answers = others ? [.yes, .yesToOthers, .no] : [.yes, .no]
        }
        open = (ask.id, dialog)
        dialog.present(over: window) { [weak self] response in
            if self?.open?.ask == ask.id { self?.open = nil }
            let index = response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            guard answers.indices.contains(index) else {
                // Another sheet was up, or the window closed: the question stays, in the list.
                if AutopilotService.shared.ask(of: ask.run)?.id == ask.id { AutopilotWindow.shared.show(run: ask.run) }
                return
            }
            let answer = answers[index]
            AutopilotService.shared.answer(ask.id, answer == .words("") ? .words(dialog.input ?? "") : answer)
        }
    }

    /// Answered elsewhere, or the run ended.
    func settled(_ ask: AutopilotAsk) {
        guard let open, open.ask == ask.id else { return }
        self.open = nil
        open.dialog.close()
    }
}

extension PageWatchNotifier {
    static func postAutopilot(run: UUID, title: String, body: String) {
        system?.post(identifier: "autopilot-\(run.uuidString)", title: title, body: body,
                     userInfo: [NotificationCenterRelay.autopilotKey: run.uuidString])
    }
}

extension MainWindowController {
    /// The tab in front as a task's start: nil fields without a web page there.
    private var autopilotStart: (tab: UUID?, url: String?) {
        guard let id = selectedTabID, let url = store.item(id)?.tab?.url, AutopilotPolicy.canStart(on: url) else { return (nil, nil) }
        return (id, url)
    }

    /// Autopilot…: the panel to write a task in. Off, or without a tool, Settings ▸ Max shows what is missing.
    func showAutopilot() {
        guard !isIncognito else { return NSSound.beep() }
        guard AutopilotService.shared.isReady else { return app.showAutopilotSettings() }
        DispatchQueue.main.async { [weak self] in self?.presentAutopilot() }
    }

    /// New Scheduled Task…: an empty schedule to fill in. It takes nothing from the page in front.
    func scheduleAutopilot() {
        guard AutopilotService.shared.isReady else { return app.showAutopilotSettings() }
        AutopilotWindow.shared.edit(AutopilotScheduleDraft(space: isIncognito ? nil : focusedSpaceID))
    }

    private func presentAutopilot() {
        guard let window, let content = window.contentView else { return }
        let start = autopilotStart
        let button = (shell.focusedCard?.toolbarHost as? PaneToolbarView)?.siteControlsButtonFrameOnScreen()
            ?? (shell.sidebarHost as? SidebarView)?.siteControlsButtonFrameOnScreen
        let midX = button.map(\.midX) ?? ((toolbarBottomOnScreen()?.cardMaxX ?? window.frame.maxX) - 40)
        let y = urlBarBottomOnScreen() ?? window.frame.maxY - 60
        let rect = content.convert(window.convertFromScreen(NSRect(x: midX - 16, y: y + 4, width: 32, height: 28)), from: nil)
        autopilotPopover.show(relativeTo: rect, of: content, host: start.url.map(AutopilotPolicy.host)) { [weak self] step in
            guard let self else { return }
            switch step {
            case .start(let task): run(autopilotTask: task, title: "")
            case .schedule(let task): AutopilotWindow.shared.edit(.init(prompt: task, startURL: start.url ?? "", space: focusedSpaceID))
            case .tasks: AutopilotWindow.shared.show()
            }
        }
    }

    /// A saved prompt from the command bar, on the page in front.
    func runSavedPrompt(_ id: UUID) {
        guard !isIncognito, let prompt = AutopilotService.shared.library.prompts.first(where: { $0.id == id }) else { return NSSound.beep() }
        guard AutopilotService.shared.isReady else { return app.showAutopilotSettings() }
        run(autopilotTask: prompt.prompt, title: prompt.name)
    }

    private func run(autopilotTask task: String, title: String) {
        let start = autopilotStart
        PageWatchNotifier.shared.requestPermissionIfNeeded()
        if AutopilotService.shared.start(task: task, title: title, tab: start.tab, url: start.url, space: focusedSpaceID) == nil {
            showToast(L10n.tr("Autopilot is still working on another task")) { AutopilotWindow.shared.show() }
        }
    }
}
