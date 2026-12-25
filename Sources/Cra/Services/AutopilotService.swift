import Foundation
import Observation

/// The tab a run works in, as `AutopilotService` needs it. The app's is Cram's own agent tools (`AutopilotPages`); the harness
/// (scripts/test-autopilot.sh) has a scripted one.
@MainActor
protocol AutopilotBrowser: AnyObject {
    /// Opens `url` in a tab for the run and waits for it. `front` brings it before the person, who asked just now.
    func open(_ url: String, space: UUID?, front: Bool, run: UUID) async throws -> UUID
    /// The page as it is now.
    func page(_ tab: UUID, run: UUID) async throws -> AutopilotPage
    /// The element `ref`, or with nil the focused one. Nil when it can't be read.
    func target(_ ref: String?, tab: UUID, run: UUID) async -> AutopilotTarget?
    /// Takes the step. The tab the step opened, if it did.
    func perform(_ action: AutopilotAction, tab: UUID, run: UUID) async throws -> UUID?
    /// A dialog the page has open, which holds everything else up.
    func dialog(_ tab: UUID) -> AutopilotDialog?
    func answer(_ dialog: AutopilotDialog, accept: Bool, tab: UUID, run: UUID) async
    /// `tab` was opened for this run, so the run goes to its pages in it rather than in one more tab.
    func adopt(_ tab: UUID, run: UUID)
    /// The run is over: its marks go, and the tabs it opened when `closes`.
    func end(run: UUID, closes: Bool)
}

/// No normal window is open to work in.
struct AutopilotNoWindow: Error {}

struct AutopilotDialog: Equatable {
    /// alert, confirm, prompt or beforeunload.
    let type: String
    let message: String
}

/// A question a run waits on.
struct AutopilotAsk: Identifiable, Equatable {
    enum Kind: Equatable {
        /// Let it take this step? `others`: "Allow Others Here" is offered.
        case step(others: Bool)
        /// The person signs in on the page, then continues.
        case signIn
        /// The run's own question, answered in words.
        case question
    }

    let id = UUID()
    let run: UUID
    let title: String
    let detail: String
    let kind: Kind
    let tab: UUID?
    /// The person started the run by hand just now, so it may ask in front of them.
    let isInteractive: Bool
}

enum AutopilotAnswer: Equatable {
    case yes, yesToOthers, no, expired, stopped
    case words(String)
}

/// Max ▸ Autopilot (Cram's own, after Dia's): runs tasks in a tab with the picked AI tool, by hand or on a schedule. The tool only
/// names steps. Every decision is CraCore's (`AutopilotPolicy`, `AutopilotLimits`, `AutopilotLibrary`); this runs the loop, asks
/// the person, keeps autopilot.json and the timetable. One run by hand and one from a schedule go at a time.
@MainActor @Observable
final class AutopilotService {
    typealias Model = @MainActor (_ instructions: String, _ prompt: String) async throws -> AutopilotAction
    /// Reads a sentence like "Every Friday at 9, check fares".
    typealias Reader = @MainActor (_ instructions: String, _ prompt: String) async throws -> AutopilotRequest

    private(set) var library: AutopilotLibrary
    /// Open questions, oldest first.
    private(set) var asks: [AutopilotAsk] = []
    /// Runs under way or waiting their turn.
    private(set) var active: Set<UUID> = []
    /// Runs under way.
    private var working: Set<UUID> = []
    /// The tab each run since launch works or worked in, for the chat beside it and its row in the sidebar.
    private(set) var tabs: [UUID: UUID] = [:]

    @ObservationIgnored private let clock: Scheduler
    @ObservationIgnored private let file: JSONStore<AutopilotLibrary>
    @ObservationIgnored private let browser: AutopilotBrowser
    @ObservationIgnored private let model: Model
    @ObservationIgnored private let reader: Reader
    @ObservationIgnored private let calendar: @MainActor () -> Calendar
    @ObservationIgnored private let enabled: @MainActor () -> Bool
    /// Why no run can start now, nil when one can.
    @ObservationIgnored private let obstacle: @MainActor () -> AutopilotProblem?
    /// What went wrong with the tool, in the person's words.
    @ObservationIgnored private let toolProblem: @MainActor (Error) -> String

    /// A run ended, and it's worth saying.
    @ObservationIgnored var ended: @MainActor (AutopilotRun, _ interactive: Bool) -> Void = { _, _ in }
    @ObservationIgnored var asked: @MainActor (AutopilotAsk) -> Void = { _ in }
    /// The question is answered or gone.
    @ObservationIgnored var settled: @MainActor (AutopilotAsk) -> Void = { _ in }

    /// Whether a repeating task still has its tab. One without a tab would go on where nobody sees it.
    @ObservationIgnored var isShown: @MainActor (_ schedule: UUID) -> Bool = { _ in true }
    /// The person removed a repeating task's tab, so it was paused.
    @ObservationIgnored var paused: @MainActor (AutopilotSchedule) -> Void = { _ in }
    @ObservationIgnored private var missing: Set<UUID> = []

    @ObservationIgnored private var jobs: [UUID: Job] = [:]
    @ObservationIgnored private var waiting: [UUID] = []
    @ObservationIgnored private var replies: [UUID: (CheckedContinuation<AutopilotAnswer, Never>, ScheduledWork)] = [:]
    @ObservationIgnored private var ticking: ScheduledWork?

    private struct Job {
        let isInteractive: Bool
        let startURL: String?
        let space: UUID?
        var tab: UUID?
        var task: Task<Void, Never>?
        var beganAt: Date?
        /// Seconds spent waiting for the person, and since when it waits now.
        var waited: TimeInterval = 0
        var asksSince: Date?

        func worked(until now: Date) -> TimeInterval? {
            beganAt.map { max(0, now.timeIntervalSince($0) - waited - (asksSince.map(now.timeIntervalSince) ?? 0)) }
        }
    }

    init(clock: Scheduler, file: JSONStore<AutopilotLibrary> = JSONStore("autopilot.json"), browser: AutopilotBrowser, model: @escaping Model,
         reader: @escaping Reader = { _, _ in throw MaxCLIError.failed },
         calendar: @escaping @MainActor () -> Calendar = { .autoupdatingCurrent }, enabled: @escaping @MainActor () -> Bool,
         obstacle: @escaping @MainActor () -> AutopilotProblem?, toolProblem: @escaping @MainActor (Error) -> String = { _ in "" }) {
        self.clock = clock
        self.file = file
        self.browser = browser
        self.model = model
        self.reader = reader
        self.calendar = calendar
        self.enabled = enabled
        self.obstacle = obstacle
        self.toolProblem = toolProblem
        library = file.load(or: { AutopilotLibrary() })
    }
}

extension AutopilotService {
    /// How often the timetable is looked at.
    static let tickInterval: TimeInterval = 20

    var isOn: Bool { enabled() }

    /// The run the person started by hand, if one is under way.
    var interactiveRun: UUID? { jobs.first { $0.value.isInteractive }?.key }

    func ask(of run: UUID) -> AutopilotAsk? { asks.first { $0.run == run } }

    func tab(of run: UUID) -> UUID? { tabs[run] }

    // MARK: What a tab shows

    /// The run whose chat `tab` shows: the one under way there, else the last one since launch.
    func run(in tab: UUID) -> AutopilotRun? {
        let here = library.runs.filter { tabs[$0.id] == tab }
        return here.last { active.contains($0.id) } ?? here.last
    }

    /// What the sidebar's rows say.
    var rowNotes: AutopilotRowNotes {
        AutopilotRowNotes(library: library, tabs: tabs, questions: Dictionary(asks.map { ($0.run, $0.title) }) { first, _ in first }, working: working)
    }

    /// `run` as the chat and the sidebar's row show it.
    func progress(of run: AutopilotRun) -> AutopilotProgress {
        AutopilotProgress(run: run, question: ask(of: run.id)?.title, isQueued: run.outcome == nil && !working.contains(run.id))
    }

    // MARK: The timetable

    /// At launch: runs a quit cut off are said to be, then the timetable starts.
    func start() {
        let cut = library.closeInterrupted(now: clock.now)
        if !cut.isEmpty {
            save()
            CraLog.note("Autopilot: runs cut off by the last quit: \(cut.count)")
            cut.forEach { ended($0, false) }
        }
        updateTimer()
    }

    private func updateTimer() {
        if library.schedules.contains(where: \.isOn) {
            guard ticking == nil else { return }
            ticking = clock.every(Self.tickInterval) { [weak self] in self?.tick() }
        } else {
            ticking?.cancel()
            ticking = nil
        }
    }

    func tick() {
        pauseRemoved()
        let due = library.takeDue(now: clock.now, calendar: calendar(), isOn: isOn)
        guard !due.run.isEmpty || !due.missed.isEmpty else { return }
        for schedule in due.run { queue(schedule) }
        save()
        updateTimer()
        for run in due.missed {
            CraLog.note("Autopilot: a scheduled task was missed (\(run.problem?.rawValue ?? "-"))")
            ended(run, false)
        }
    }

    /// Pauses the repeating tasks whose tab is gone. Looked at twice: a tab on its way to another Space or synced again is only
    /// gone for a moment.
    private func pauseRemoved() {
        let gone = library.schedules.filter { $0.isOn && !isShown($0.id) }
        for schedule in gone where missing.contains(schedule.id) {
            turn(schedule.id, on: false)
            CraLog.note("Autopilot: a repeating task was paused, its tab is gone")
            paused(schedule)
        }
        missing = Set(gone.map(\.id)).subtracting(missing)
    }

    /// The Mac's time zone or clock changed.
    func retime() {
        library.retime(now: clock.now, calendar: calendar())
        save()
        tick()
    }

    /// Autopilot's switch went off: what runs stops. The schedules stay in the list.
    func stopAll() { Array(active).forEach(stop) }

    func flush() { file.flush() }

    private func save() { file.save(library) }

    // MARK: Prompts and schedules

    @discardableResult
    func keep(_ prompt: SavedPrompt) -> Bool {
        defer { save() }
        return library.keep(prompt)
    }

    func removePrompt(_ id: UUID) {
        library.removePrompt(id)
        save()
    }

    @discardableResult
    func keep(_ schedule: AutopilotSchedule) -> Bool {
        defer {
            save()
            updateTimer()
        }
        return library.keep(schedule)
    }

    func makeSchedule(id: UUID = UUID(), name: String, prompt: String, startURL: String?, space: UUID?, timing: AutopilotTiming,
                      template: AutopilotTemplate? = nil) -> AutopilotSchedule {
        AutopilotSchedule(id: id, name: name, prompt: prompt, startURL: startURL, spaceID: space, timing: timing, template: template, now: clock.now, calendar: calendar())
    }

    /// The Morning Brief over these Favorites, to show the person first. Nil when none is a site it can read.
    func morningBrief(favorites: [String], space: UUID?) -> AutopilotSchedule? {
        MorningBrief.schedule(favorites: favorites, space: space, now: clock.now, calendar: calendar())
    }

    /// "Every Friday at 9, check fares" as a schedule to show the person first: it isn't kept. Nil when the sentence doesn't say
    /// when, or no tool is ready. Throws when the tool fails.
    func readSchedule(_ sentence: String, startURL: String?, space: UUID?) async throws -> AutopilotSchedule? {
        guard isOn, obstacle() == nil, !SavedPrompt.cleanPrompt(sentence).isEmpty else { return nil }
        let request = try await reader(AutopilotRequest.instructions, AutopilotRequest.prompt(sentence, now: clock.now, calendar: calendar()))
        return request.schedule(startURL: startURL, space: space, now: clock.now, calendar: calendar())
    }

    func turn(_ id: UUID, on: Bool) {
        guard let schedule = library.schedule(id) else { return }
        keep(schedule.turned(on: on, now: clock.now, calendar: calendar()))
    }

    func removeSchedule(_ id: UUID) {
        library.removeSchedule(id)
        save()
        updateTimer()
    }

    func read(_ run: UUID) {
        guard library.run(run)?.isUnread == true else { return }
        library.read(run)
        save()
    }

    /// A repeating task's page was looked at.
    func readAll(of schedule: UUID) {
        guard library.hasNews(schedule) else { return }
        library.readAll(of: schedule)
        save()
    }

    func removeRun(_ id: UUID) {
        library.removeRun(id)
        if library.run(id) == nil { tabs[id] = nil }
        save()
    }

    // MARK: Starting and stopping

    /// Runs `task` for the person now, on the page in `tab` when there is one. `isNewTab`: the tab was made for the task, so the
    /// run opens `url`, or what it finds first, in it. Nil when a run of theirs is under way already.
    @discardableResult
    func start(task: String, title: String = "", tab: UUID?, isNewTab: Bool = false, url: String?, space: UUID?) -> UUID? {
        let prompt = SavedPrompt(name: title, prompt: task)
        guard interactiveRun == nil, !prompt.prompt.isEmpty else { return nil }
        let run = AutopilotRun(title: prompt.name, task: prompt.prompt, startedAt: clock.now)
        if let tab, isNewTab { browser.adopt(tab, run: run.id) }
        tabs[run.id] = tab
        begin(run, Job(isInteractive: true, startURL: url, space: space, tab: isNewTab ? nil : tab))
        return run.id
    }

    /// Run Now on a schedule, or on a run of one that was missed.
    func runNow(_ id: UUID) {
        guard let schedule = library.schedule(id) else { return }
        queue(schedule)
        save()
    }

    private func queue(_ schedule: AutopilotSchedule) {
        let run = AutopilotRun(scheduleID: schedule.id, title: schedule.name, task: schedule.prompt, startedAt: clock.now)
        library.record(run)
        jobs[run.id] = Job(isInteractive: false, startURL: schedule.startURL, space: schedule.spaceID)
        active.insert(run.id)
        waiting.append(run.id)
        next()
    }

    private func next() {
        guard let id = waiting.first, !jobs.contains(where: { !$0.value.isInteractive && $0.value.task != nil }),
              let run = library.run(id), let job = jobs[id] else { return }
        waiting.removeFirst()
        begin(run, job)
    }

    private func begin(_ run: AutopilotRun, _ job: Job) {
        library.record(run)
        jobs[run.id] = job
        jobs[run.id]?.beganAt = clock.now
        active.insert(run.id)
        working.insert(run.id)
        save()
        CraLog.note("Autopilot: started a task (\(job.isInteractive ? "by hand" : "scheduled"))")
        jobs[run.id]?.task = Task { @MainActor [weak self] in await self?.work(run.id) }
    }

    /// Ends the run at once. A step already sent to the page can't be taken back, and nothing after it happens.
    func stop(_ id: UUID) {
        guard active.contains(id) else { return }
        finish(id, .stopped)
    }

    private func finish(_ id: UUID, _ outcome: AutopilotOutcome, problem: AutopilotProblem? = nil, answer: String = "") {
        guard let job = jobs.removeValue(forKey: id), let run = library.run(id) else { return }
        waiting.removeAll { $0 == id }
        active.remove(id)
        working.remove(id)
        job.task?.cancel()
        for ask in asks where ask.run == id { settle(ask, .stopped) }
        // A scheduled task's tab goes once it is done; one that didn't finish stays, to look at.
        browser.end(run: id, closes: !job.isInteractive && outcome == .done)
        let over = run.ended(outcome, problem: problem, answer: answer, worked: job.worked(until: clock.now), at: clock.now)
        library.record(over)
        save()
        CraLog.note("Autopilot: a task ended: \(outcome.rawValue)\(problem.map { " (\($0.rawValue))" } ?? ""), \(over.steps.count) steps, \(over.approvedSteps.count) allowed")
        ended(over, job.isInteractive)
        next()
    }

    // MARK: Asking

    /// The person's answer to a question still open.
    func answer(_ id: UUID, _ answer: AutopilotAnswer) {
        guard let ask = asks.first(where: { $0.id == id }) else { return }
        settle(ask, answer)
    }

    private func settle(_ ask: AutopilotAsk, _ answer: AutopilotAnswer) {
        asks.removeAll { $0.id == ask.id }
        guard let (reply, expiry) = replies.removeValue(forKey: ask.id) else { return }
        expiry.cancel()
        settled(ask)
        reply.resume(returning: answer)
    }

    private func put(_ run: UUID, title: String, detail: String, kind: AutopilotAsk.Kind) async -> AutopilotAnswer {
        guard let job = jobs[run] else { return .stopped }
        let ask = AutopilotAsk(run: run, title: title, detail: detail, kind: kind, tab: tabs[run], isInteractive: job.isInteractive)
        jobs[run]?.asksSince = clock.now
        defer {
            if let since = jobs[run]?.asksSince { jobs[run]?.waited += clock.now.timeIntervalSince(since) }
            jobs[run]?.asksSince = nil
        }
        return await withCheckedContinuation { reply in
            replies[ask.id] = (reply, clock.after(AutopilotLimits.answerWait) { [weak self] in self?.settle(ask, .expired) })
            asks.append(ask)
            CraLog.note("Autopilot: asks the person")
            asked(ask)
        }
    }

    // MARK: The loop

    private func work(_ id: UUID) async {
        guard let run = library.run(id), let job = jobs[id] else { return }
        if let problem = isOn ? obstacle() : .turnedOff { return finish(id, .failed, problem: problem) }
        var policy = AutopilotPolicy(task: run.task, startURL: job.startURL)
        var limits = AutopilotLimits()
        var history: [String] = []
        var typed: [(field: String, text: String)] = []
        var typedOn = ""
        var toolFailures = 0

        if job.tab == nil, let url = job.startURL {
            guard AutopilotPolicy.canStart(on: url) else { return finish(id, .failed, problem: .pageFailed) }
            do { goes(id, to: try await browser.open(url, space: job.space, front: job.isInteractive, run: id)) } catch {
                return finish(id, .failed, problem: error is AutopilotNoWindow ? .noWindow : .pageFailed)
            }
            note(id, L10n.tr("Opened \(URL(string: url)?.host() ?? url)"))
        }

        while jobs[id] != nil {
            let began = clock.now
            var waited: TimeInterval = 0
            /// The person's answer, without the wait counting as work.
            func person(_ title: String, _ detail: String, _ kind: AutopilotAsk.Kind) async -> AutopilotAnswer {
                let from = clock.now
                let answer = await put(id, title: title, detail: detail, kind: kind)
                waited += clock.now.timeIntervalSince(from)
                return answer
            }

            // The page's own dialog comes first: nothing else works while it is up.
            if let tab = jobs[id]?.tab, let dialog = browser.dialog(tab) {
                var accept = dialog.type == "alert"
                if !accept {
                    let words = AutopilotWords.question(.dialog(dialog.message), action: AutopilotAction(.click), target: nil,
                                                        pageURL: typedOn.isEmpty ? job.startURL ?? "" : typedOn, typed: [])
                    switch await person(words.title, words.detail, .step(others: false)) {
                    case .yes, .yesToOthers, .words: accept = true
                    case .no: accept = false
                    case .expired: return finish(id, .unanswered, problem: .unanswered)
                    case .stopped: return
                    }
                    note(id, accept ? L10n.tr("Accepted the page’s question") : L10n.tr("Declined the page’s question"), approved: accept)
                }
                history.append("The page showed a dialog (“\(dialog.message.prefix(200))”) and it was \(accept ? "accepted" : "declined").")
                await browser.answer(dialog, accept: accept, tab: tab, run: id)
                if Task.isCancelled { return }
                if let problem = limits.count("dialog", page: AutopilotPage(url: "", title: "", controls: "", text: "\(history.count)"), failed: false,
                                              took: clock.now.timeIntervalSince(began) - waited) { return finish(id, .failed, problem: problem) }
                continue
            }

            // What the page is now.
            var page = AutopilotPage(url: "", title: "", controls: "", text: "(No page is open yet. Use open.)")
            if let tab = jobs[id]?.tab {
                do { page = try await browser.page(tab, run: id) } catch {
                    if Task.isCancelled || jobs[id] == nil { return }
                    if browser.dialog(tab) != nil { continue }
                    page.text = "(The page couldn't be read. Wait for it or open another.)"
                    page.controls = "\(error.localizedDescription.prefix(200))"
                }
                if Task.isCancelled || jobs[id] == nil { return }
                if !page.url.isEmpty, policy.pageRefusal(page.url) == .localNetwork { return finish(id, .failed, problem: .localNetwork) }
            }
            if page.url != typedOn {
                typed = []
                typedOn = page.url
            }

            // The one next step.
            let action: AutopilotAction
            do {
                let prompt = AutopilotPrompt.prompt(task: run.task, page: page, history: history, stepsLeft: limits.stepsLeft,
                                                    today: clock.now.formatted(date: .complete, time: .shortened), nonce: UUID().uuidString)
                action = try await model(AutopilotPrompt.instructions, prompt)
                toolFailures = 0
            } catch {
                if Task.isCancelled || jobs[id] == nil { return }
                toolFailures += 1
                if (error as? MaxCLIError)?.isLasting == true || toolFailures >= 3 {
                    return finish(id, .failed, problem: .toolFailed, answer: toolProblem(error))
                }
                continue
            }
            if Task.isCancelled || jobs[id] == nil { return }

            var failed = false
            switch action.kind {
            case .done: return finish(id, .done, answer: action.text ?? action.note)
            case .fail: return finish(id, .failed, problem: .gaveUp, answer: action.text ?? action.note)
            case .ask:
                switch await person(L10n.tr("Autopilot has a question"), action.text ?? action.note, .question) {
                case .words(let words): history.append("You asked the person: \(action.text ?? "") They answered: \(words)")
                case .expired: return finish(id, .unanswered, problem: .unanswered)
                case .stopped: return
                case .yes, .yesToOthers, .no: history.append("You asked the person: \(action.text ?? "") They gave no answer. Go on without it or finish.")
                }
                note(id, AutopilotWords.step(action, target: nil, pageURL: page.url))
            default:
                let result = await take(action, page: page, run: id, policy: &policy, typed: &typed, person: person)
                guard let result, jobs[id] != nil, !Task.isCancelled else { return }
                failed = result.failed
                history.append([action.note, result.said].filter { !$0.isEmpty }.joined(separator: " → "))
            }
            if let problem = limits.count(action.signature, page: page, failed: failed, took: clock.now.timeIntervalSince(began) - waited) {
                return finish(id, .failed, problem: problem)
            }
        }
    }

    /// One step through the policy and, when it says so, the person. Nil when the run has ended meanwhile.
    private func take(_ action: AutopilotAction, page: AutopilotPage, run id: UUID, policy: inout AutopilotPolicy, typed: inout [(field: String, text: String)],
                      person: @MainActor (String, String, AutopilotAsk.Kind) async -> AutopilotAnswer) async -> (said: String, failed: Bool)? {
        let tab = jobs[id]?.tab
        guard tab != nil || action.kind == .open else { return ("There is no page yet. Use open.", true) }
        let needsTarget = [.click, .fill, .choose].contains(action.kind) || action.kind == .press && action.key == .enter
        if [.click, .fill, .choose].contains(action.kind), action.ref == nil { return ("The step named no ref.", true) }
        func read() async -> AutopilotTarget? {
            guard needsTarget, let tab else { return nil }
            return await browser.target(action.kind == .press ? nil : action.ref, tab: tab, run: id)
        }
        let target = await read()
        guard jobs[id] != nil else { return nil }
        var approved = false
        switch policy.decide(action, target: target, pageURL: page.url) {
        case .free: break
        case .refuse(let refusal): return (AutopilotWords.refusal(refusal), true)
        case .signIn:
            switch await person(L10n.tr("Sign in to go on"), L10n.tr("\(URL(string: page.url)?.host() ?? page.url) wants you to sign in. Autopilot never fills in passwords. Sign in on the page, then continue."), .signIn) {
            case .yes, .yesToOthers, .words: return ("The person dealt with the sign-in. Look at the page again.", false)
            case .no:
                finish(id, .stopped)
                return nil
            case .expired:
                finish(id, .unanswered, problem: .unanswered)
                return nil
            case .stopped: return nil
            }
        case .ask(let reason):
            let words = AutopilotWords.question(reason, action: action, target: target, pageURL: page.url, typed: typed)
            switch await person(words.title, words.detail, .step(others: AutopilotPolicy.offersOthers(reason))) {
            case .yes, .words: policy.allowed(reason, pageURL: page.url, others: false)
            case .yesToOthers: policy.allowed(reason, pageURL: page.url, others: true)
            case .no:
                policy.deny(action, target: target, pageURL: page.url)
                note(id, L10n.tr("You said no: \(AutopilotWords.step(action, target: target, pageURL: page.url))"))
                return ("The person said no to this step.", false)
            case .expired:
                finish(id, .unanswered, problem: .unanswered)
                return nil
            case .stopped: return nil
            }
            approved = true
            // The yes was for what the page showed then.
            let now = await read()
            guard jobs[id] != nil else { return nil }
            if now != target { return ("The page changed while the person was asked, so nothing was done. Look again.", false) }
        }
        do {
            let said: String
            if action.kind == .open {
                let url = AutopilotPolicy.address(action.text ?? "")
                let job = jobs[id]
                goes(id, to: try await browser.open(url, space: job?.space, front: job?.isInteractive == true, run: id))
                said = "Opened \(url)."
            } else {
                // Said before it happens: a send that then fails to answer was still allowed and may have gone through.
                if approved { note(id, AutopilotWords.step(action, target: target, pageURL: page.url), approved: true) }
                if let child = try await browser.perform(action, tab: tab!, run: id), jobs[id] != nil {
                    goes(id, to: child)
                    said = "Done. It opened a new tab, which you are on now."
                } else { said = "Done." }
            }
            guard jobs[id] != nil else { return nil }
            if action.kind == .open || !approved { note(id, AutopilotWords.step(action, target: target, pageURL: page.url), approved: approved) }
            if action.kind == .fill {
                let field = target.map { $0.name.isEmpty ? L10n.tr("Text") : $0.name } ?? L10n.tr("Text")
                typed.removeAll { $0.field == field }
                typed.append((field, action.text ?? ""))
            }
            return ("\(AutopilotWords.step(action, target: target, pageURL: page.url)). \(said)", false)
        } catch {
            guard jobs[id] != nil else { return nil }
            if error is AutopilotNoWindow {
                finish(id, .failed, problem: .noWindow)
                return nil
            }
            return ("That didn't work: \(error.localizedDescription.prefix(300))", true)
        }
    }

    /// The run works in `tab` from here on.
    private func goes(_ id: UUID, to tab: UUID) {
        guard jobs[id] != nil else { return }
        jobs[id]?.tab = tab
        if tabs[id] != tab { tabs[id] = tab }
    }

    private func note(_ id: UUID, _ text: String, approved: Bool = false) {
        guard var run = library.run(id), run.outcome == nil else { return }
        run.steps.append(.init(text: text, approved: approved))
        library.record(run)
        save()
    }
}
