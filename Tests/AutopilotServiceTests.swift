import Foundation

/// Max ▸ Autopilot with the production service, a manual clock, a scripted page and a scripted model: what it does by itself,
/// what it asks, how each run ends, and that a schedule never goes by unsaid. Never the wall clock, a real page or a real tool.
@main
enum AutopilotServiceTests {
    private static var checks = 0

    @MainActor
    static func main() async {
        let data = FileManager.default.temporaryDirectory.appendingPathComponent("cra-autopilot-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: data) }
        setenv("CRA_DATA_DIR", data.path, 1)
        await aTaskReadsClicksAndAnswers()
        await aSendWaitsForThePerson()
        await aNoIsNotDoneOrAskedAgain()
        await aPageThatChangedWhileAskedIsNotClicked()
        await passwordsStayThePersons()
        await stoppingEndsARunAtAnyPoint()
        await stoppingWhileItAsksTakesTheQuestionAway()
        await aQuestionNobodyAnswersEndsTheRun()
        await aQuestionInWordsGoesBackToTheTool()
        await thePagesOwnDialogIsThePersons()
        await aToolThatIsSignedOutEndsTheRunAtOnce()
        await aRunGoingInCirclesEnds()
        await thePageCannotLeadToTheLocalNetwork()
        await nothingStartsWhileOffOrWithoutATool()
        await aScheduleRunsAtItsTimeAndClosesItsTab()
        await aScheduleTheMacSleptThroughIsSaid()
        await schedulesRunOneAfterAnother()
        await aRunCutOffByAQuitIsSaidAtLaunch()
        await aStepInANewTabIsFollowed()
        await aTaskWorksInTheTabMadeForIt()
        await theTabSaysHowItsTaskIsGoing()
        await workingTimeLeavesTheWaitOut()
        await aSentenceBecomesASchedule()
        aRepeatingTaskWithoutItsTabIsPaused()
        print("Autopilot: \(checks) checks passed")
    }

    // MARK: The pieces

    @MainActor
    private final class Site: AutopilotBrowser {
        var url = "https://shop.example.com/"
        var text = "Kettles"
        var targets: [String: AutopilotTarget] = [:]
        var performed: [AutopilotAction] = []
        var opened: [String] = []
        var closed: [Bool] = []
        var open: AutopilotDialog?
        var answers: [Bool] = []
        var child: UUID?
        var adopted: UUID?
        var usedTabs: [UUID] = []
        var afterStep: (AutopilotAction) -> Void = { _ in }

        func open(_ url: String, space: UUID?, front: Bool, run: UUID) async throws -> UUID {
            opened.append(url)
            self.url = url
            return adopted ?? UUID()
        }
        func adopt(_ tab: UUID, run: UUID) { adopted = tab }
        func page(_ tab: UUID, run: UUID) async throws -> AutopilotPage {
            usedTabs.append(tab)
            return AutopilotPage(url: url, title: "Shop", controls: targets.keys.sorted().joined(separator: "\n"), text: text)
        }
        func target(_ ref: String?, tab: UUID, run: UUID) async -> AutopilotTarget? { targets[ref ?? "focused"] }
        func perform(_ action: AutopilotAction, tab: UUID, run: UUID) async throws -> UUID? {
            performed.append(action)
            afterStep(action)
            defer { child = nil }
            return child
        }
        func dialog(_ tab: UUID) -> AutopilotDialog? { open }
        func answer(_ dialog: AutopilotDialog, accept: Bool, tab: UUID, run: UUID) async {
            answers.append(accept)
            open = nil
        }
        func end(run: UUID, closes: Bool) { closed.append(closes) }
    }

    @MainActor
    private final class Bench {
        let clock = ManualScheduler(now: ISO8601DateFormatter().date(from: "2026-12-25T08:00:00Z")!)
        let site = Site()
        var script: [AutopilotAction]
        var prompts: [String] = []
        var error: Error?
        var request: AutopilotRequest?
        var isOn = true
        var obstacle: AutopilotProblem?
        var ended: [AutopilotRun] = []
        var asked: [AutopilotAsk] = []
        /// The model waits here until released.
        var holds = false
        let file = "autopilot-\(UUID().uuidString).json"
        private(set) var service: AutopilotService!

        init(_ script: [AutopilotAction]) {
            self.script = script
            service = make()
        }

        func make() -> AutopilotService {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            let s = AutopilotService(clock: clock, file: JSONStore(file), browser: site, model: { [self] _, prompt in
                prompts.append(prompt)
                while holds { try await Task.sleep(nanoseconds: 1_000_000) }
                if let error { throw error }
                return script.isEmpty ? AutopilotAction(.done, text: "Nothing left") : script.removeFirst()
            }, reader: { [self] _, prompt in
                prompts.append(prompt)
                guard let request else { throw MaxCLIError.failed }
                return request
            }, calendar: { calendar }, enabled: { [self] in isOn }, obstacle: { [self] in obstacle }, toolProblem: { "tool: \($0)" })
            s.ended = { [self] run, _ in ended.append(run) }
            s.asked = { [self] in asked.append($0) }
            return s
        }

        func start(_ task: String = "Find a kettle") -> UUID { service.start(task: task, tab: UUID(), url: site.url, space: nil)! }

        /// Lets the run go on until `condition`, a few thousand turns of the main actor at most.
        func until(_ what: String, _ condition: () -> Bool) async {
            for _ in 0..<5000 where !condition() {
                await Task.yield()
                try? await Task.sleep(nanoseconds: 100_000)
            }
            expect(condition(), "in time: \(what)")
        }

        func answered(_ answer: AutopilotAnswer) async {
            await until("a question") { !service.asks.isEmpty }
            if let ask = service.asks.first { service.answer(ask.id, answer) }
        }

        func over() async -> AutopilotRun {
            await until("the run ends") { service.active.isEmpty }
            return ended.last ?? AutopilotRun(title: "none", task: "", startedAt: clock.now)
        }
    }

    private static let next = AutopilotTarget(name: "Next")
    private static let send = AutopilotTarget(name: "Send")

    private static func expect(_ condition: Bool, _ what: String, line: UInt = #line) {
        checks += 1
        if !condition {
            print("FAIL: \(what) (line \(line))")
            exit(1)
        }
    }

    // MARK: Runs

    @MainActor static func aTaskReadsClicksAndAnswers() async {
        let b = Bench([AutopilotAction(.click, ref: "e1", note: "The kettles are on the next page."), AutopilotAction(.done, text: "It costs $20.")])
        b.site.targets["e1"] = next
        _ = b.start()
        let run = await b.over()
        expect(run.outcome == .done && run.answer == "It costs $20." && run.isUnread, "done, with the tool's answer")
        expect(run.steps.map(\.text) == ["Clicked “Next” on shop.example.com"] && run.approvedSteps.isEmpty, "each step is kept: \(run.steps)")
        expect(b.asked.isEmpty && b.site.performed.count == 1, "a harmless step isn't asked about")
        expect(b.prompts[1].contains("The kettles are on the next page. → Clicked “Next”"), "the tool is told what was done")
        expect(b.site.closed == [false], "the person's own tab stays")
    }

    @MainActor static func aSendWaitsForThePerson() async {
        let b = Bench([AutopilotAction(.fill, ref: "e2", text: "Hello"), AutopilotAction(.click, ref: "e1"), AutopilotAction(.done, text: "Sent")])
        b.site.targets = ["e1": send, "e2": AutopilotTarget(tag: "input", name: "Message", type: "text", isEditable: true)]
        _ = b.start()
        await b.until("it asks") { !b.service.asks.isEmpty }
        expect(b.site.performed.map(\.kind) == [.fill], "nothing is sent before the answer")
        expect(b.asked[0].title == "Let Autopilot send this on shop.example.com?" && b.asked[0].detail.contains("Message: “Hello”"), "the question shows what goes: \(b.asked[0])")
        await b.answered(.yes)
        let run = await b.over()
        expect(run.outcome == .done && run.approvedSteps.map(\.text) == ["Clicked “Send” on shop.example.com"], "the yes is kept with the step")
        expect(!run.steps.contains { $0.text.contains("Hello") }, "what was typed isn't")
    }

    @MainActor static func aNoIsNotDoneOrAskedAgain() async {
        let b = Bench([AutopilotAction(.click, ref: "e1"), AutopilotAction(.click, ref: "e1"), AutopilotAction(.done, text: "Not sent")])
        b.site.targets["e1"] = send
        _ = b.start()
        await b.answered(.no)
        let run = await b.over()
        expect(b.site.performed.isEmpty && b.asked.count == 1, "a no is final")
        expect(run.steps.map(\.text) == ["You said no: Clicked “Send” on shop.example.com"], "\(run.steps)")
    }

    @MainActor static func aPageThatChangedWhileAskedIsNotClicked() async {
        let b = Bench([AutopilotAction(.click, ref: "e1"), AutopilotAction(.done, text: "x")])
        b.site.targets["e1"] = send
        _ = b.start()
        await b.until("it asks") { !b.service.asks.isEmpty }
        b.site.targets["e1"] = AutopilotTarget(name: "Send to everyone")
        await b.answered(.yes)
        _ = await b.over()
        expect(b.site.performed.isEmpty, "the yes was for another button")
        expect(b.prompts.last?.contains("The page changed while the person was asked") == true, "and the tool looks again")
    }

    @MainActor static func passwordsStayThePersons() async {
        let form = AutopilotTarget.Form(hasPassword: true)
        let b = Bench([AutopilotAction(.fill, ref: "p", text: "hunter2"), AutopilotAction(.fill, ref: "u", text: "me"), AutopilotAction(.done, text: "In")])
        b.site.targets = ["p": AutopilotTarget(tag: "input", type: "password", form: form, isEditable: true),
                          "u": AutopilotTarget(tag: "input", name: "Email", type: "email", form: form, isEditable: true)]
        _ = b.start()
        await b.until("it hands over") { !b.service.asks.isEmpty }
        expect(b.asked[0].kind == .signIn, "the person signs in")
        await b.answered(.yes)
        let run = await b.over()
        expect(b.site.performed.isEmpty && run.outcome == .done, "nothing was typed into the form")
    }

    @MainActor static func stoppingEndsARunAtAnyPoint() async {
        let b = Bench([AutopilotAction(.click, ref: "e1")])
        b.site.targets["e1"] = next
        b.holds = true
        let id = b.start()
        await b.until("the tool is asked") { !b.prompts.isEmpty }
        expect(b.service.interactiveRun == id && b.service.start(task: "Another", tab: nil, url: nil, space: nil) == nil, "one by hand at a time")
        b.service.stop(id)
        expect(b.service.active.isEmpty && b.ended.last?.outcome == .stopped && b.ended.last?.isUnread == false, "stopped at once")
        b.holds = false
        for _ in 0..<50 { try? await Task.sleep(nanoseconds: 1_000_000) }
        expect(b.site.performed.isEmpty && b.ended.count == 1, "the answer that came later does nothing")
    }

    @MainActor static func stoppingWhileItAsksTakesTheQuestionAway() async {
        let b = Bench([AutopilotAction(.click, ref: "e1")])
        b.site.targets["e1"] = send
        let id = b.start()
        await b.until("it asks") { !b.service.asks.isEmpty }
        var settled = 0
        b.service.settled = { _ in settled += 1 }
        b.service.stop(id)
        expect(b.service.asks.isEmpty && settled == 1 && b.service.library.run(id)?.outcome == .stopped, "the question goes with the run")
        for _ in 0..<20 { try? await Task.sleep(nanoseconds: 1_000_000) }
        expect(b.site.performed.isEmpty, "and nothing was sent")
    }

    @MainActor static func aQuestionNobodyAnswersEndsTheRun() async {
        let b = Bench([AutopilotAction(.click, ref: "e1")])
        b.site.targets["e1"] = send
        _ = b.start()
        await b.until("it asks") { !b.service.asks.isEmpty }
        b.clock.advance(by: AutopilotLimits.answerWait + 1)
        let run = await b.over()
        expect(run.outcome == .unanswered && b.site.performed.isEmpty && run.isUnread, "it ends without sending and says so")
    }

    @MainActor static func aQuestionInWordsGoesBackToTheTool() async {
        let b = Bench([AutopilotAction(.ask, text: "Which colour?"), AutopilotAction(.done, text: "Red it is")])
        _ = b.start()
        await b.until("it asks") { !b.service.asks.isEmpty }
        expect(b.asked[0].kind == .question && b.asked[0].detail == "Which colour?", "in its words")
        await b.answered(.words("Red"))
        _ = await b.over()
        expect(b.prompts[1].contains("They answered: Red"), "the answer reaches the tool")
    }

    @MainActor static func thePagesOwnDialogIsThePersons() async {
        let b = Bench([AutopilotAction(.click, ref: "e1"), AutopilotAction(.done, text: "Kept")])
        b.site.targets["e1"] = next
        b.site.afterStep = { _ in b.site.open = AutopilotDialog(type: "confirm", message: "Delete everything?") }
        _ = b.start()
        await b.until("it asks") { !b.service.asks.isEmpty }
        expect(b.asked[0].detail == "Delete everything?", "the page's question is shown")
        await b.answered(.no)
        _ = await b.over()
        expect(b.site.answers == [false], "and declined")
        let alert = Bench([AutopilotAction(.done, text: "x")])
        alert.site.open = AutopilotDialog(type: "alert", message: "Hi")
        _ = alert.start()
        _ = await alert.over()
        expect(alert.asked.isEmpty && alert.site.answers == [true], "a notice is only closed")
    }

    @MainActor static func aToolThatIsSignedOutEndsTheRunAtOnce() async {
        let b = Bench([])
        b.error = MaxCLIError.signedOut
        _ = b.start()
        let run = await b.over()
        expect(run.problem == .toolFailed && run.answer == "tool: signedOut" && b.prompts.count == 1, "asked once, with why")
        let slow = Bench([])
        slow.error = MaxCLIError.timedOut
        _ = slow.start()
        _ = await slow.over()
        expect(slow.prompts.count == 3, "a slow one gets three tries")
    }

    @MainActor static func aRunGoingInCirclesEnds() async {
        let b = Bench(Array(repeating: AutopilotAction(.click, ref: "e1"), count: 10))
        b.site.targets["e1"] = next
        _ = b.start()
        let run = await b.over()
        expect(run.problem == .goingInCircles && b.site.performed.count == 3, "after three of the same")
    }

    @MainActor static func thePageCannotLeadToTheLocalNetwork() async {
        let b = Bench([AutopilotAction(.click, ref: "e1"), AutopilotAction(.click, ref: "e1")])
        b.site.targets["e1"] = next
        b.site.afterStep = { _ in b.site.url = "http://192.168.1.1/admin" }
        _ = b.start()
        let run = await b.over()
        expect(run.problem == .localNetwork && b.prompts.count == 1, "a redirect there ends the run before the page is shown to the tool")
    }

    @MainActor static func nothingStartsWhileOffOrWithoutATool() async {
        let b = Bench([])
        b.obstacle = .noTool
        _ = b.start()
        let first = await b.over()
        expect(first.problem == .noTool && b.prompts.isEmpty, "without a tool")
        b.isOn = false
        _ = b.start()
        let second = await b.over()
        expect(second.problem == .turnedOff && b.prompts.isEmpty, "while off")
    }

    @MainActor static func aStepInANewTabIsFollowed() async {
        let b = Bench([AutopilotAction(.click, ref: "e1"), AutopilotAction(.done, text: "x")])
        b.site.targets["e1"] = next
        let child = UUID()
        b.site.child = child
        _ = b.start()
        _ = await b.over()
        expect(b.site.usedTabs.last == child, "the run goes on in the tab its step opened")
    }

    // MARK: Schedules

    @MainActor private static func daily(_ b: Bench, _ name: String = "News", hour: Int = 9) -> AutopilotSchedule {
        let s = b.service.makeSchedule(name: name, prompt: "Sum up \(name)", startURL: "https://news.example.com/", space: nil, timing: .daily(hour: hour, minute: 0))
        b.service.keep(s)
        return s
    }

    @MainActor static func aScheduleRunsAtItsTimeAndClosesItsTab() async {
        let b = Bench([AutopilotAction(.done, text: "Three stories")])
        b.service.start()
        let schedule = daily(b)
        b.clock.advance(by: 3590)
        expect(b.service.active.isEmpty, "not before nine")
        b.clock.advance(by: 40)
        let run = await b.over()
        expect(run.outcome == .done && run.scheduleID == schedule.id && b.site.opened == ["https://news.example.com/"], "it ran on its page")
        expect(b.site.closed == [true], "and closed the tab it opened")
        expect(b.service.library.unread == 1, "the result waits to be read")
        b.service.read(run.id)
        expect(b.service.library.unread == 0, "until it is")
    }

    @MainActor static func aScheduleTheMacSleptThroughIsSaid() async {
        let b = Bench([AutopilotAction(.done, text: "Late")])
        b.service.start()
        let schedule = daily(b)
        b.clock.advance(by: 8 * 3600)
        await b.until("it is said") { !b.ended.isEmpty }
        // The manual clock coalesces a long jump into its last tick, as a Mac waking does.
        expect(b.ended[0].outcome == .missed && b.ended[0].isUnread && b.service.library.runs(of: schedule.id).count == 1, "missed, once: \(b.ended)")
        b.service.runNow(schedule.id)
        let run = await b.over()
        expect(run.outcome == .done, "and Run Now runs it")
    }

    @MainActor static func schedulesRunOneAfterAnother() async {
        let b = Bench([AutopilotAction(.done, text: "1"), AutopilotAction(.done, text: "2")])
        let first = daily(b, "A"), second = daily(b, "B")
        b.holds = true
        b.service.runNow(first.id)
        b.service.runNow(second.id)
        await b.until("the first asks its tool") { !b.prompts.isEmpty }
        expect(b.service.active.count == 2 && b.prompts.count == 1, "the second waits, in the list")
        b.holds = false
        _ = await b.over()
        expect(b.ended.map(\.title) == ["A", "B"], "in order")
    }

    /// A task written in the bar gets a tab of its own, and its chat is there from the first moment.
    @MainActor static func aTaskWorksInTheTabMadeForIt() async {
        let b = Bench([AutopilotAction(.open, text: "https://shop.example.com/kettles"), AutopilotAction(.done, text: "Found")])
        let tab = UUID()
        b.holds = true
        let id = b.service.start(task: "Find a kettle on shop.example.com", tab: tab, isNewTab: true, url: nil, space: nil)!
        expect(b.service.run(in: tab)?.id == id && b.service.tab(of: id) == tab, "its tab has the run before any page is open")
        b.holds = false
        let run = await b.over()
        expect(b.site.adopted == tab && b.site.usedTabs == [tab], "and it opens its page there: \(b.site.usedTabs)")
        expect(b.prompts.first?.contains("No page is open yet") == true, "the empty tab isn't read")
        expect(b.service.run(in: tab)?.id == run.id && b.service.run(in: UUID()) == nil, "the result stays with the tab")
    }

    @MainActor static func theTabSaysHowItsTaskIsGoing() async {
        let b = Bench([AutopilotAction(.click, ref: "e2"), AutopilotAction(.done, text: "Sent it")])
        b.site.targets = ["e2": send]
        let tab = UUID()
        func progress() -> AutopilotProgress? { b.service.run(in: tab).map(b.service.progress) }
        _ = b.service.start(task: "Send it", tab: tab, url: b.site.url, space: nil)
        expect(progress()?.phase == .working && progress()?.hasDot == false, "it works")
        await b.until("a question") { !b.service.asks.isEmpty }
        expect(progress()?.phase == .asking && progress()?.line == b.service.asks[0].title && progress()?.hasDot == true, "the question is the tab's line")
        expect(b.service.asks[0].tab == tab, "and knows its tab")
        await b.answered(.yes)
        _ = await b.over()
        expect(progress()?.phase == .done && progress()?.hasDot == true, "done, and not read yet")
        let first = daily(b, "A"), second = daily(b, "B")
        b.holds = true
        b.service.runNow(first.id)
        b.service.runNow(second.id)
        await b.until("the first works") { b.prompts.count > 2 }
        let phases = b.service.library.runs.suffix(2).map { b.service.progress(of: $0).phase }
        expect(phases == [.working, .queued], "the second waits its turn: \(phases)")
        b.holds = false
        _ = await b.over()
        expect(b.service.library.hasNews(first.id) && b.service.library.latest(of: first.id)?.outcome == .done, "a repeating task has news")
        b.service.readAll(of: first.id)
        expect(!b.service.library.hasNews(first.id) && b.service.library.hasNews(second.id), "until its page is looked at")
    }

    @MainActor static func workingTimeLeavesTheWaitOut() async {
        let b = Bench([AutopilotAction(.click, ref: "e2"), AutopilotAction(.done, text: "Sent it")])
        b.site.targets = ["e2": send]
        b.site.afterStep = { _ in b.clock.advance(by: 14) }
        _ = b.start()
        await b.until("a question") { !b.service.asks.isEmpty }
        b.clock.advance(by: 600)
        await b.answered(.yes)
        let run = await b.over()
        expect(run.worked == 14, "ten minutes of waiting aren't work: \(run.worked ?? -1)")
        b.site.afterStep = { _ in }
        b.script = [AutopilotAction(.click, ref: "e2")]
        let stopped = b.start()
        await b.until("a question") { !b.service.asks.isEmpty }
        b.clock.advance(by: 300)
        b.service.stop(stopped)
        expect(b.service.library.run(stopped)?.worked == 0, "nor when it is stopped while it asks")
    }

    @MainActor static func aSentenceBecomesASchedule() async {
        let b = Bench([])
        b.request = AutopilotRequest(name: "Lisbon fares", task: "Check fares to Lisbon", repeats: .weekly, days: ["friday"], time: "09:00")
        let schedule = try? await b.service.readSchedule("Every Friday at 9, check fares to Lisbon", startURL: nil, space: nil)
        expect(schedule?.timing == .weekly(days: [6], hour: 9, minute: 0) && schedule?.prompt == "Check fares to Lisbon", "it is read")
        expect(b.service.library.schedules.isEmpty, "and not kept before the person says so")
        b.request = nil
        let failed = await Task { @MainActor in try await b.service.readSchedule("Every day", startURL: nil, space: nil) }.result
        expect({ if case .failure = failed { true } else { false } }(), "a tool that fails says so")
        let asked = b.prompts.count
        b.obstacle = .noTool
        let none = try? await b.service.readSchedule("Every day", startURL: nil, space: nil)
        expect(none == nil && b.prompts.count == asked, "nothing is asked without a tool")
    }

    /// Removing the pinned tab is how a person ends it, so it must not go on unseen. A tab that is only on its way somewhere counts.
    @MainActor static func aRepeatingTaskWithoutItsTabIsPaused() {
        let b = Bench([])
        var shown = true
        var paused: [String] = []
        b.service.isShown = { _ in shown }
        b.service.paused = { paused.append($0.name) }
        let schedule = daily(b, "A", hour: 23)
        b.service.tick()
        shown = false
        b.service.tick()
        shown = true
        b.service.tick()
        shown = false
        b.service.tick()
        expect(b.service.library.schedule(schedule.id)?.isOn == true && paused.isEmpty, "a tab gone for a moment")
        b.service.tick()
        expect(b.service.library.schedule(schedule.id)?.isOn == false && paused == ["A"], "gone for good, it is paused and said")
        b.service.tick()
        expect(paused == ["A"], "once")
    }

    @MainActor static func aRunCutOffByAQuitIsSaidAtLaunch() async {
        let b = Bench([])
        b.holds = true
        let id = b.start()
        await b.until("it works") { !b.prompts.isEmpty }
        b.service.flush()
        waitForPersistenceWrites()
        let relaunched = b.make()
        relaunched.start()
        expect(relaunched.library.run(id)?.outcome == .interrupted && b.ended.last?.problem == .quit, "it says Cram quit")
        b.service.stop(id)
        b.holds = false
    }
}
