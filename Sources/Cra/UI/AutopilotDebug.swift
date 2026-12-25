import AppKit

/// What Autopilot told the person since launch, for scenarios: they can't see a notification or a toast.
@MainActor
enum AutopilotDebug {
    static var ended: [AutopilotRun] = []
}

/// `cra://debug?autopilot=<step>&label=<label>`: Autopilot for scenarios (Tests/Scenarios/autopilot.scenario), with
/// `AutopilotScript` in the AI tool's place.
///   setting:on|off   Settings ▸ Max ▸ Autopilot
///   open             the panel for the front tab, then "autopilot panel <label>: shown|none"
///   start:<script>   the panel's Start with that task
///   allow, others, deny, words:<text>   the answer to the oldest question
///   daily:<url>|<script>   a daily schedule at 0:00; runSchedule is Run Now on every schedule; removeSchedules drops them
///   save:<script>    a saved prompt named "Fixture prompt"; runPrompt runs it as the command bar does
///   stop             Stop on every run
///   newSchedule      New Scheduled Task…, as from the command bar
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                CraLog.note("autopilot panel \(label): \(self?.autopilotPopover.isShown == true ? "shown" : "none")")
            }
        case "allow": answer(.yes)
        case "others": answer(.yesToOthers)
        case "deny": answer(.no)
        case "runSchedule": service.library.schedules.forEach { service.runNow($0.id) }
        case "removeSchedules": service.library.schedules.forEach { service.removeSchedule($0.id) }
        case "runPrompt": service.library.prompts.first.map { runSavedPrompt($0.id) }
        case "stop": service.stopAll()
        case "newSchedule": scheduleAutopilot()
        case "window": AutopilotWindow.shared.show()
        case "settled": settle(service, label: label, tries: 300)
        case "state":
            let library = service.library
            CraLog.note("autopilot \(label): on=\(service.isOn ? 1 : 0) active=\(service.active.count) asks=\(service.asks.count) question=\"\(service.asks.first?.title ?? "")\" schedules=\(library.schedules.count) prompts=\(library.prompts.count) runs=\(library.runs.count) unread=\(library.unread) told=\(AutopilotDebug.ended.count) window=\(AutopilotWindow.shared.isVisible ? 1 : 0) scheduling=\(AutopilotWindow.shared.isScheduling ? 1 : 0)")
            if let run = library.runs.last {
                CraLog.note("autopilot \(label) run: outcome=\(run.outcome?.rawValue ?? "none") problem=\(run.problem?.rawValue ?? "none") answer=\"\(run.answer)\" steps=\(run.steps.count) allowed=\(run.approvedSteps.count)")
            }
        default:
            if let on = rest("setting:") { store.settings.autopilot = on == "on" }
            else if let task = rest("start:") {
                if autopilotPopover.isShown { autopilotPopover.act(.start(task)) } else { CraLog.note("autopilot panel \(label): none") }
            } else if let words = rest("words:") { answer(.words(words)) }
            else if let task = rest("save:") { service.keep(SavedPrompt(name: "Fixture prompt", prompt: task)) }
            else if let made = rest("daily:") {
                let halves = made.components(separatedBy: "|")
                service.keep(service.makeSchedule(name: "Fixture schedule", prompt: halves.last ?? "", startURL: halves.first, space: nil, timing: .daily(hour: 0, minute: 0)))
            }
        }
    }

    private func settle(_ service: AutopilotService, label: String, tries: Int) {
        guard !service.active.isEmpty, service.asks.isEmpty, tries > 0 else { return debugAutopilot("state", label: label) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.settle(service, label: label, tries: tries - 1) }
    }
}
