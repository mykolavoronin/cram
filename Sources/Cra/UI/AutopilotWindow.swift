import AppKit
import SwiftUI

/// Autopilot Tasks: everything Autopilot is asked to do in one place. Questions that wait, what runs now with Stop, the
/// schedules, the saved prompts, and how every run ended, the missed and failed ones too. From Window in the menu bar, the
/// command bar, a new task's page, Settings ▸ Max and every Autopilot notification.
@MainActor
final class AutopilotWindow {
    static let shared = AutopilotWindow()
    private var panel: NSPanel?
    private let state = AutopilotWindowState()
    var isVisible: Bool { panel?.isVisible == true }
    /// A schedule is being written.
    var isScheduling: Bool { state.schedule != nil }

    func show(run: UUID? = nil) {
        if let run {
            state.opened = run
            AutopilotService.shared.read(run)
        }
        let p = panel ?? make()
        panel = p
        p.makeKeyAndOrderFront(nil)
    }

    /// A schedule's fields, filled in from a new repeating task's page.
    func edit(_ draft: AutopilotScheduleDraft) {
        state.schedule = draft
        show()
    }

    private func make() -> NSPanel {
        let size = NSSize(width: 520, height: 600)
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        p.title = L10n.tr("Autopilot Tasks")
        p.isReleasedWhenClosed = false
        // Over the page: somebody signing in for a task still sees Continue.
        p.level = .floating
        p.hidesOnDeactivate = true
        p.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        let host = NSHostingView(rootView: AutopilotTasks(state: state))
        host.sizingOptions = []
        p.contentView = host
        p.contentMinSize = NSSize(width: 440, height: 360)
        p.setContentSize(size)
        if let screen = TestScreen.screen ?? NSScreen.main {
            let v = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: v.maxX - p.frame.width - 24, y: v.maxY - p.frame.height - 24))
        }
        return p
    }
}

@MainActor @Observable
final class AutopilotWindowState {
    /// The run whose steps show.
    var opened: UUID?
    var schedule: AutopilotScheduleDraft?
    var prompt: SavedPromptDraft?
}

struct SavedPromptDraft: Equatable {
    var id = UUID()
    var name = ""
    var prompt = ""
}

/// A schedule while it is written.
struct AutopilotScheduleDraft: Equatable {
    enum Repeats: CaseIterable { case once, daily, weekly }

    var id = UUID()
    var name = ""
    var prompt = ""
    var startURL = ""
    var space: UUID?
    var repeats = Repeats.daily
    var at = Calendar.autoupdatingCurrent.date(bySettingHour: 9, minute: 0, second: 0, of: Date().addingTimeInterval(86_400)) ?? Date()
    var days: Set<Int> = [2]
    var template: AutopilotTemplate?

    var timing: AutopilotTiming {
        let time = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: at)
        let hour = time.hour ?? 9, minute = time.minute ?? 0
        return switch repeats {
        case .once: .once(at)
        case .daily: .daily(hour: hour, minute: minute)
        case .weekly: .weekly(days: days, hour: hour, minute: minute)
        }
    }

    /// Why it can't be kept as it is.
    var problem: String? {
        if SavedPrompt.cleanPrompt(prompt).isEmpty { return L10n.tr("Say what Autopilot should do.") }
        if let address, !AutopilotPolicy.canStart(on: address) { return L10n.tr("That isn’t a web address.") }
        if repeats == .weekly, days.isEmpty { return L10n.tr("Pick at least one day.") }
        if repeats == .once, at.isAtOrBefore(Date()) { return L10n.tr("Pick a time that is still to come.") }
        return nil
    }

    var address: String? {
        let typed = startURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? nil : AutopilotPolicy.address(typed)
    }
}

extension AutopilotScheduleDraft {
    init(_ schedule: AutopilotSchedule) {
        self.init(id: schedule.id, name: schedule.name, prompt: schedule.prompt, startURL: schedule.startURL ?? "", space: schedule.spaceID, template: schedule.template)
        let base = at
        func time(_ hour: Int, _ minute: Int) -> Date { Calendar.autoupdatingCurrent.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base }
        switch schedule.timing {
        case .once(let date): (repeats, at) = (.once, date)
        case .daily(let hour, let minute): (repeats, at) = (.daily, time(hour, minute))
        case .weekly(let days, let hour, let minute):
            (repeats, at) = (.weekly, time(hour, minute))
            self.days = days
        }
    }
}

private struct AutopilotTasks: View {
    @Bindable var state: AutopilotWindowState
    private var service: AutopilotService { .shared }

    var body: some View {
        let library = service.library
        let running = library.runs.filter { service.active.contains($0.id) }
        let ended = library.runs.filter { $0.outcome != nil }.sorted { ($0.endedAt ?? $0.startedAt) > ($1.endedAt ?? $1.startedAt) }
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 18) {
                if !service.isReady { off }
                if !service.asks.isEmpty {
                    section(L10n.tr("Waiting for You")) {
                        rows(service.asks) { AutopilotAskRow(ask: $0) }
                    }
                }
                if !running.isEmpty {
                    section(L10n.tr("Running")) {
                        rows(running) { AutopilotRunRow(run: $0, state: state) }
                    }
                }
                schedules(library)
                prompts(library)
                section(L10n.tr("Results")) {
                    if ended.isEmpty { note(L10n.tr("Every task that ran, failed or was missed shows here.")) } else {
                        rows(ended) { AutopilotRunRow(run: $0, state: state) }
                    }
                }
            }
            .padding(20)
        }
        .background(Color(nsColor: SettingsPalette.window))
    }

    private var off: some View {
        SettingsCard {
            SettingsCardRow {
                Text(service.isOn ? L10n.tr("Autopilot has no AI tool to run on, so scheduled tasks will fail.")
                                  : L10n.tr("Autopilot is off, so scheduled tasks don’t run."))
                    .font(.system(size: Design.TypeSize.body)).fixedSize(horizontal: false, vertical: true)
            } trailing: {
                Button(L10n.tr("Open Settings")) { (NSApp.delegate as? AppDelegate)?.showAutopilotSettings() }.controlSize(.small)
            }
        }
    }

    private func schedules(_ library: AutopilotLibrary) -> some View {
        section(L10n.tr("Schedules"), add: L10n.tr("New Schedule"), { state.schedule = AutopilotScheduleDraft() }) {
            VStack(spacing: 0) {
                if let draft = state.schedule, library.schedule(draft.id) == nil {
                    AutopilotScheduleEditor(state: state)
                    if !library.schedules.isEmpty { SettingsCardDivider() }
                }
                if library.schedules.isEmpty, state.schedule == nil { note(L10n.tr("Nothing is scheduled.")) }
                rows(library.schedules) { schedule in
                    if state.schedule?.id == schedule.id { AutopilotScheduleEditor(state: state) } else {
                        AutopilotScheduleRow(schedule: schedule, last: library.runs(of: schedule.id).last { $0.outcome != nil }, state: state)
                    }
                }
            }
        } footer: {
            Text(L10n.tr("Scheduled tasks run while Cra is open and this Mac is awake. One that was due less than three hours ago still runs; after that it is listed as missed."))
        }
    }

    private func prompts(_ library: AutopilotLibrary) -> some View {
        section(L10n.tr("Saved Prompts"), add: L10n.tr("New Prompt"), { state.prompt = SavedPromptDraft() }) {
            VStack(spacing: 0) {
                if let draft = state.prompt, !library.prompts.contains(where: { $0.id == draft.id }) {
                    SavedPromptEditor(state: state)
                    if !library.prompts.isEmpty { SettingsCardDivider() }
                }
                if library.prompts.isEmpty, state.prompt == nil { note(L10n.tr("Keep a task you use often, then run it by name from the command bar.")) }
                rows(library.prompts) { prompt in
                    if state.prompt?.id == prompt.id { SavedPromptEditor(state: state) } else { SavedPromptRow(prompt: prompt, state: state) }
                }
            }
        } footer: { EmptyView() }
    }

    // MARK: Pieces

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        section(title, add: nil, {}, content) { EmptyView() }
    }

    private func section(_ title: String, add: String?, _ adds: @escaping () -> Void, @ViewBuilder _ content: () -> some View,
                         @ViewBuilder footer: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: Design.TypeSize.body, weight: .semibold))
                Spacer(minLength: 8)
                if let add { Button(add, action: adds).controlSize(.small) }
            }
            SettingsCard { content() }
            footer().font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rows<Item: Identifiable>(_ items: [Item], @ViewBuilder _ row: @escaping (Item) -> some View) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if item.id != items.first?.id { SettingsCardDivider() }
                row(item)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: Design.TypeSize.body)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SettingsMetrics.cardRowInset).padding(.vertical, 10)
    }
}

/// A question a run waits on, with its answers.
private struct AutopilotAskRow: View {
    let ask: AutopilotAsk
    @State private var words = ""
    private var service: AutopilotService { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ask.title).font(.system(size: Design.TypeSize.body, weight: .medium))
            Text(ask.detail).font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if ask.kind == .question {
                TextField(L10n.tr("Your answer"), text: $words).textFieldStyle(.roundedBorder).onSubmit(answer)
            }
            HStack(spacing: 8) {
                if let tab = ask.tab { Button(L10n.tr("Show Page")) { AutopilotTab.show(tab) } }
                Button(L10n.tr("Stop Task")) { service.stop(ask.run) }
                Spacer(minLength: 8)
                switch ask.kind {
                case .step(let others):
                    Button(L10n.tr("Don’t Allow")) { service.answer(ask.id, .no) }
                    if others { Button(L10n.tr("Allow Others Here")) { service.answer(ask.id, .yesToOthers) } }
                    Button(L10n.tr("Allow")) { service.answer(ask.id, .yes) }.buttonStyle(.borderedProminent)
                case .signIn:
                    Button(L10n.tr("Continue")) { service.answer(ask.id, .yes) }.buttonStyle(.borderedProminent)
                case .question:
                    Button(L10n.tr("Skip")) { service.answer(ask.id, .no) }
                    Button(L10n.tr("Answer"), action: answer).buttonStyle(.borderedProminent).disabled(words.isEmpty)
                }
            }
        }
        .autopilotCell()
    }

    private func answer() {
        if !words.isEmpty { service.answer(ask.id, .words(words)) }
    }
}

/// A run, under way or over. A click shows what was asked, every step, and the whole answer.
private struct AutopilotRunRow: View {
    let run: AutopilotRun
    let state: AutopilotWindowState
    private var service: AutopilotService { .shared }
    private var isActive: Bool { service.active.contains(run.id) }
    private var isOpen: Bool { state.opened == run.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                mark.frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text(run.title).font(.system(size: Design.TypeSize.body, weight: run.isUnread ? .semibold : .regular)).lineLimit(1)
                    Text(line).font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary).lineLimit(isOpen ? nil : 2)
                }
                Spacer(minLength: 8)
                if isActive {
                    if let tab = service.tab(of: run.id) { Button(L10n.tr("Show Page")) { AutopilotTab.show(tab) } }
                    Button(L10n.tr("Stop")) { service.stop(run.id) }
                } else if run.outcome == .missed || run.outcome == .interrupted, let schedule = service.library.schedule(run.scheduleID) {
                    Button(L10n.tr("Run Now")) { service.runNow(schedule.id) }
                }
                Image(systemName: "chevron.right").font(.system(size: Design.TypeSize.badge, weight: .semibold)).foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0)).frame(height: 16)
            }
            if isOpen { steps }
        }
        .controlSize(.small)
        .autopilotCell()
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(ReduceMotion.isOn ? nil : .snappy(duration: Design.Motion.sidebarSlide)) { state.opened = isOpen ? nil : run.id }
            service.read(run.id)
        }
        .accessibilityElement(children: .contain)
    }

    private var line: String {
        guard let outcome = run.outcome else { return run.summary }
        let when = AutopilotWords.date(run.endedAt ?? run.startedAt)
        return outcome == .done ? "\(when) · \(run.summary)" : "\(when) · \(AutopilotWords.outcome(outcome)) · \(run.summary)"
    }

    @ViewBuilder private var mark: some View {
        switch run.outcome {
        case nil: ProgressView().controlSize(.small).scaleEffect(0.7)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .stopped: Image(systemName: "stop.circle").foregroundStyle(.secondary)
        case .failed, .missed, .interrupted, .unanswered: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(run.task).foregroundStyle(.secondary)
            ForEach(Array(run.steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: step.approved ? "hand.thumbsup.fill" : "circle.fill")
                        .font(.system(size: step.approved ? 9 : 4)).frame(width: 12).foregroundStyle(step.approved ? Color.accentColor : .secondary)
                    Text(step.approved ? L10n.tr("\(step.text) (you allowed this)") : step.text)
                }
            }
            if !run.answer.isEmpty { Text(run.answer).padding(.top, 4) }
            if !isActive {
                Button(L10n.tr("Remove")) { service.removeRun(run.id) }.controlSize(.small).padding(.top, 2)
            }
        }
        .font(.system(size: Design.TypeSize.caption))
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 24)
    }
}

private struct AutopilotScheduleRow: View {
    let schedule: AutopilotSchedule
    /// Its latest run that ended.
    let last: AutopilotRun?
    let state: AutopilotWindowState
    private var service: AutopilotService { .shared }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(schedule.name).font(.system(size: Design.TypeSize.body)).lineLimit(1)
                Text(when).font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                if let last, let outcome = last.outcome {
                    Text(L10n.tr("Last run \(AutopilotWords.date(last.endedAt ?? last.startedAt)): \(AutopilotWords.outcome(outcome))"))
                        .font(.system(size: Design.TypeSize.caption)).foregroundStyle(outcome == .done ? Color.secondary : .orange)
                }
            }
            Spacer(minLength: 8)
            Button(L10n.tr("Run Now")) { service.runNow(schedule.id) }
            Button(L10n.tr("Edit")) { state.schedule = AutopilotScheduleDraft(schedule) }
            Button(L10n.tr("Remove")) { (NSApp.delegate as? AppDelegate)?.removeRepeat(schedule.id) }
            Toggle(schedule.name, isOn: Binding(get: { schedule.isOn }, set: { on in
                service.turn(schedule.id, on: on)
                // Its tab may be gone, which is what paused it.
                if on, let kept = service.library.schedule(schedule.id) { (NSApp.delegate as? AppDelegate)?.pinRepeat(kept) }
            }))
                .labelsHidden().toggleStyle(.switch)
        }
        .controlSize(.small)
        .autopilotCell()
    }

    private var when: String {
        let timing = AutopilotWords.when(schedule)
        guard schedule.isOn, let next = schedule.nextAt else { return timing }
        if case .once = schedule.timing { return timing }
        return "\(timing) · \(L10n.tr("Next: \(AutopilotWords.date(next))"))"
    }
}

private struct AutopilotScheduleEditor: View {
    @Bindable var state: AutopilotWindowState
    @State private var showsProblem = false

    var body: some View {
        let draft = Binding(get: { state.schedule ?? AutopilotScheduleDraft() }, set: { if state.schedule != nil { state.schedule = $0 } })
        VStack(alignment: .leading, spacing: 8) {
            TextField(L10n.tr("Name (optional)"), text: draft.name).textFieldStyle(.roundedBorder)
            TextField(L10n.tr("What should Autopilot do?"), text: draft.prompt, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(3...8)
            TextField(L10n.tr("Web address to start on (optional)"), text: draft.startURL).textFieldStyle(.roundedBorder)
            HStack(spacing: 8) {
                Picker(L10n.tr("Repeat"), selection: draft.repeats) {
                    Text(L10n.tr("Once")).tag(AutopilotScheduleDraft.Repeats.once)
                    Text(L10n.tr("Every Day")).tag(AutopilotScheduleDraft.Repeats.daily)
                    Text(L10n.tr("Every Week")).tag(AutopilotScheduleDraft.Repeats.weekly)
                }
                .labelsHidden().fixedSize()
                DatePicker(L10n.tr("Time"), selection: draft.at, displayedComponents: draft.wrappedValue.repeats == .once ? [.date, .hourAndMinute] : .hourAndMinute)
                    .labelsHidden().fixedSize()
                Spacer(minLength: 0)
                spaces(draft.space)
            }
            if draft.wrappedValue.repeats == .weekly { weekdays(draft.days) }
            if showsProblem, let problem = draft.wrappedValue.problem {
                Text(problem).font(.system(size: Design.TypeSize.caption)).foregroundStyle(.red)
            }
            Text(L10n.tr("If it needs your yes to send, buy, post or delete something, it notifies you and waits an hour."))
                .font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(L10n.tr("Cancel")) { state.schedule = nil }
                Button(L10n.tr("Done"), action: save).buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.small)
        .autopilotCell()
    }

    @ViewBuilder private func spaces(_ space: Binding<UUID?>) -> some View {
        if let store = (NSApp.delegate as? AppDelegate)?.store {
            Picker(L10n.tr("Space"), selection: space) {
                Text(L10n.tr("Space in Use")).tag(UUID?.none)
                ForEach(store.orderedSpaces.filter { !store.isIncognito(space: $0.id) }) { Text($0.title).tag(UUID?.some($0.id)) }
            }
            .labelsHidden().fixedSize()
        }
    }

    private func weekdays(_ days: Binding<Set<Int>>) -> some View {
        HStack(spacing: 4) {
            ForEach(AutopilotWords.weekdays(), id: \.self) { day in
                Toggle(AutopilotWords.weekday(day), isOn: Binding(get: { days.wrappedValue.contains(day) }, set: { on in
                    if on { days.wrappedValue.insert(day) } else { days.wrappedValue.remove(day) }
                }))
                .toggleStyle(.button)
            }
        }
    }

    private func save() {
        guard let draft = state.schedule, draft.problem == nil else {
            showsProblem = true
            return
        }
        let service = AutopilotService.shared
        (NSApp.delegate as? AppDelegate)?.pinRepeat(service.makeSchedule(id: draft.id, name: draft.name, prompt: draft.prompt, startURL: draft.address,
                                                                         space: draft.space, timing: draft.timing, template: draft.template))
        PageWatchNotifier.shared.requestPermissionIfNeeded()
        state.schedule = nil
    }
}

private struct SavedPromptRow: View {
    let prompt: SavedPrompt
    let state: AutopilotWindowState

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(prompt.name).font(.system(size: Design.TypeSize.body)).lineLimit(1)
                if prompt.prompt != prompt.name {
                    Text(prompt.prompt).font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Button(L10n.tr("Schedule…")) { state.schedule = AutopilotScheduleDraft(name: prompt.name, prompt: prompt.prompt) }
            Button(L10n.tr("Edit")) { state.prompt = SavedPromptDraft(id: prompt.id, name: prompt.name, prompt: prompt.prompt) }
            Button(L10n.tr("Remove")) { AutopilotService.shared.removePrompt(prompt.id) }
        }
        .controlSize(.small)
        .autopilotCell()
    }
}

private struct SavedPromptEditor: View {
    @Bindable var state: AutopilotWindowState

    var body: some View {
        let draft = Binding(get: { state.prompt ?? SavedPromptDraft() }, set: { if state.prompt != nil { state.prompt = $0 } })
        VStack(alignment: .leading, spacing: 8) {
            TextField(L10n.tr("Name (optional)"), text: draft.name).textFieldStyle(.roundedBorder)
            TextField(L10n.tr("What should Autopilot do?"), text: draft.prompt, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(3...8)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(L10n.tr("Cancel")) { state.prompt = nil }
                Button(L10n.tr("Done")) {
                    let kept = draft.wrappedValue
                    AutopilotService.shared.keep(SavedPrompt(id: kept.id, name: kept.name, prompt: kept.prompt))
                    state.prompt = nil
                }
                .buttonStyle(.borderedProminent)
                .disabled(SavedPrompt.cleanPrompt(draft.wrappedValue.prompt).isEmpty)
            }
        }
        .controlSize(.small)
        .autopilotCell()
    }
}

@MainActor
private enum AutopilotTab {
    /// Brings the page a run works on to the front.
    static func show(_ tab: UUID) {
        guard let app = NSApp.delegate as? AppDelegate, let space = app.store.spaceID(ofItem: tab) else { return }
        let window = app.useNormalWindow(forSpace: space)
        app.store.selectTab(tab, in: space, window: window.windowID)
        window.showWindow(nil)
    }
}

private extension View {
    func autopilotCell() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SettingsMetrics.cardRowInset).padding(.vertical, 10)
    }
}
