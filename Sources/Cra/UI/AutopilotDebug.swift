import AppKit

/// For scenarios: what Autopilot told the person since launch, since they can't see a notification or a toast.
@MainActor
enum AutopilotDebug {
    static var ended: [AutopilotRun] = []
    /// Whether the person counts as being in Cram, whatever app is in front (autopilot=looking:on|off); nil asks the Mac.
    static var looking: Bool?
    static var isActive: Bool { looking ?? NSApp.isActive }
}

/// `cra://debug?autopilot=<step>&label=<label>`: Autopilot for scenarios (Tests/Scenarios/autopilot.scenario), with
/// `AutopilotScript` in the AI tool's place.
///   setting:on|off   Settings ▸ Max ▸ Autopilot
///   looking:on|off   the person is in Cram, or in another app: what they see end isn't news
///   open             Autopilot…, the new task's page beside the front tab, then "autopilot page <label>: title= offers= card= problem= picture=" or none
///   newRepeat        New Repeating Task…, then the same line
///   page             that line for the page on screen
///   write:<text>     writes that on the page and sends it
///   brief            the page's Morning Brief; keep and cancel answer the card that asks
///   allow, others, deny, words:<text>   the answer to the oldest question
///   daily:<url>|<script>   a daily schedule at 0:00; runSchedule is Run Now on every schedule; removeSchedules drops them
///   save:<script>    a saved prompt named "Fixture prompt"; runPrompt runs it as the command bar does
///   watch            puts the page the last run worked in in front, for cdp=
///   stop             Stop on every run
///   openRepeat       opens the first schedule's tab; repeatTab says "autopilot repeat <label>: tab= pinned= dot= line= page="
///   newSchedule      an empty schedule in the Autopilot Tasks window
///   window           the Autopilot Tasks window
///   settled          waits until nothing runs or a question is open, then state
///   state            "autopilot <label>: on= active= asks= question= schedules= prompts= runs= unread= told=", then the latest run:
///                    "autopilot <label> run: outcome= problem= answer= steps= allowed="
extension MainWindowController {
    func debugAutopilot(_ step: String, label: String) {
        let service = AutopilotService.shared
        func rest(_ prefix: String) -> String? { step.hasPrefix(prefix) ? String(step.dropFirst(prefix.count)) : nil }
        func answer(_ answer: AutopilotAnswer) { if let ask = service.asks.first { service.answer(ask.id, answer) } }
        switch step {
        case "open":
            showAutopilot()
            tellStartPage(label)
        case "newRepeat":
            scheduleAutopilot()
            tellStartPage(label)
        case "page": tellStartPage(label)
        case "brief": startPage?.debugOfferBrief()
        case "keep": startPage?.debugAnswer(true)
        case "cancel": startPage?.debugAnswer(false)
        case "allow": answer(.yes)
        case "others": answer(.yesToOthers)
        case "deny": answer(.no)
        case "runSchedule": service.library.schedules.forEach { service.runNow($0.id) }
        case "removeSchedules": service.library.schedules.forEach { app.removeRepeat($0.id) }
        case "runPrompt": service.library.prompts.first.map { runSavedPrompt($0.id) }
        case "watch":
            if let run = service.library.runs.last, let tab = service.tab(of: run.id) { store.selectTab(tab, window: windowID); refresh() }
        case "stop": service.stopAll()
        case "newSchedule": AutopilotWindow.shared.edit(AutopilotScheduleDraft())
        case "window": AutopilotWindow.shared.show()
        case "repeatTab":
            let tab = service.library.schedules.first.flatMap { s in store.allTabs().first { $0.tab?.url == RepeatTab.url(s.id) } }
            let note = tab.flatMap { service.rowNotes.note(tab: $0.id, url: $0.tab?.url ?? "") }
            CraLog.note("autopilot repeat \(label): tab=\(tab == nil ? 0 : 1) pinned=\(tab.map { store.isPinned($0.id) } == true ? 1 : 0) dot=\(note?.hasDot == true ? 1 : 0) mark=\(note.map { "\($0.mark)" } ?? "") line=\"\(note?.line ?? "")\" page=\(currentBrowser is RepeatBrowser ? 1 : 0)")
        case "openRepeat":
            let tab = service.library.schedules.first.flatMap { s in store.allTabs().first { $0.tab?.url == RepeatTab.url(s.id) } }
            if let tab, let space = store.spaceID(ofItem: tab.id) { store.selectTab(tab.id, in: space, window: windowID) }
        case "settled": settle(service, label: label, tries: 300)
        case "state":
            let library = service.library
            CraLog.note("autopilot \(label): on=\(service.isOn ? 1 : 0) active=\(service.active.count) asks=\(service.asks.count) question=\"\(service.asks.first?.title ?? "")\" schedules=\(library.schedules.count) prompts=\(library.prompts.count) runs=\(library.runs.count) unread=\(library.unread) told=\(AutopilotDebug.ended.count) window=\(AutopilotWindow.shared.isVisible ? 1 : 0) scheduling=\(AutopilotWindow.shared.isScheduling ? 1 : 0)")
            if let run = library.runs.last {
                CraLog.note("autopilot \(label) run: outcome=\(run.outcome?.rawValue ?? "none") problem=\(run.problem?.rawValue ?? "none") answer=\"\(run.answer)\" steps=\(run.steps.count) allowed=\(run.approvedSteps.count)")
            }
        default:
            if let on = rest("setting:") { store.settings.autopilot = on == "on" }
            else if let on = rest("looking:") { AutopilotDebug.looking = on == "on" }
            else if let task = rest("write:") { startPage?.debugSend(task) }
            else if let words = rest("words:") { answer(.words(words)) }
            else if let task = rest("save:") { service.keep(SavedPrompt(name: "Fixture prompt", prompt: task)) }
            else if let made = rest("daily:") {
                let halves = made.components(separatedBy: "|")
                app.pinRepeat(service.makeSchedule(name: "Fixture schedule", prompt: halves.last ?? "", startURL: halves.first, space: nil, timing: .daily(hour: 0, minute: 0)))
            }
        }
    }

    /// A page opens a turn or two after the click.
    private func tellStartPage(_ label: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            CraLog.note("autopilot page \(label): \(self?.startPage?.debugLook ?? "none")")
        }
    }

    private func settle(_ service: AutopilotService, label: String, tries: Int) {
        guard !service.active.isEmpty, service.asks.isEmpty, tries > 0 else { return debugAutopilot("state", label: label) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.settle(service, label: label, tries: tries - 1) }
    }
}
