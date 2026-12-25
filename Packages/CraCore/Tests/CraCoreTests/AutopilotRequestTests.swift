import CraCore
import Foundation
import Testing

/// A repeating task written in one sentence, and how a task's tab shows its run.
struct AutopilotRequestTests {
    let calendar = AutopilotRunTests.calendar
    /// Friday 25 December 2026, 10:00 in Kyiv.
    let now = AutopilotRunTests.date("2026-12-25T08:00:00Z")

    func timing(_ repeats: AutopilotRequest.Repeats, days: [String] = [], date: String? = nil, time: String? = nil) -> AutopilotTiming? {
        AutopilotRequest(name: "", task: "Look", repeats: repeats, days: days, date: date, time: time).timing(now: now, calendar: calendar)
    }

    @Test func theTimeIsWhatTheToolRead() throws {
        #expect(timing(.daily, time: "18:30") == .daily(hour: 18, minute: 30))
        #expect(timing(.daily) == .daily(hour: 9, minute: 0), "in the morning when no time is given")
        #expect(timing(.weekly, days: ["monday", "friday"], time: "08:05") == .weekly(days: [2, 6], hour: 8, minute: 5))
        #expect(timing(.once, date: "2026-12-26", time: "12:00") == .once(AutopilotRunTests.date("2026-12-26T10:00:00Z")))
    }

    @Test(arguments: [
        AutopilotRequest(name: "", task: "Look", repeats: .unclear),
        AutopilotRequest(name: "", task: "Look", repeats: .weekly),
        AutopilotRequest(name: "", task: "Look", repeats: .weekly, days: ["friday", "someday"]),
        AutopilotRequest(name: "", task: "Look", repeats: .daily, time: "25:00"),
        AutopilotRequest(name: "", task: "Look", repeats: .daily, time: "nine"),
        AutopilotRequest(name: "", task: "Look", repeats: .once, date: "2026-12-25", time: "09:59"),
        AutopilotRequest(name: "", task: "Look", repeats: .once, date: "2027-02-30", time: "09:00"),
        AutopilotRequest(name: "", task: "Look", repeats: .once, time: "09:00"),
        AutopilotRequest(name: "", task: "  ", repeats: .daily, time: "09:00"),
    ]) func aTimeCramCannotRunAtIsNotGuessed(_ request: AutopilotRequest) {
        #expect(request.schedule(startURL: nil, space: nil, now: now, calendar: calendar) == nil)
    }

    @Test func theQuestionSaysWhatDayItIs() throws {
        let prompt = AutopilotRequest.prompt("Tomorrow at noon, remind me", now: now, calendar: calendar)
        #expect(prompt.contains("Friday 2026-12-25 10:00") && prompt.hasSuffix("Tomorrow at noon, remind me"))
        let json = #"{"name":"Fares","task":"Check fares","repeats":"weekly","days":["friday"],"date":null,"time":"09:00"}"#
        let request = try JSONDecoder().decode(AutopilotRequest.self, from: Data(json.utf8))
        let schedule = try #require(request.schedule(startURL: "https://a.example/", space: nil, now: now, calendar: calendar))
        #expect(schedule.name == "Fares" && schedule.nextAt == AutopilotRunTests.date("2027-01-01T07:00:00Z"))
    }

    @Test func theTabsLineSaysWhereTheRunIs() {
        var run = AutopilotRun(title: "Fares", task: "Check fares", startedAt: now)
        #expect(AutopilotProgress(run: run).line == "Reading the page")
        run.steps = [.init(text: "Opened a.example")]
        #expect(AutopilotProgress(run: run).line == "Opened a.example")
        let asks = AutopilotProgress(run: run, question: "Send this booking?")
        #expect(asks.phase == .asking && asks.line == "Send this booking?" && asks.hasDot)
        let done = AutopilotProgress(run: run.ended(.done, worked: 14, at: now), locale: Locale(identifier: "en_US"))
        #expect(done.phase == .done && done.hasDot && done.worked?.contains("14") == true)
        let stopped = AutopilotProgress(run: run.ended(.stopped, worked: 0.2, at: now))
        #expect(stopped.phase == .stopped && !stopped.hasDot && stopped.worked == nil)
        #expect(AutopilotProgress(run: run.ended(.missed, at: now)).phase == .unfinished)
    }

    @Test func workingTimeIsKept() throws {
        let run = AutopilotRun(title: "Fares", task: "Check fares", startedAt: now).ended(.done, worked: 14, at: now)
        let loaded = try JSONDecoder().decode(AutopilotRun.self, from: JSONEncoder().encode(run))
        #expect(loaded.worked == 14)
    }
}

/// The line and the dot in the sidebar.
struct AutopilotRowNotesTests {
    let calendar = AutopilotRunTests.calendar
    let locale = Locale(identifier: "en_US")
    let now = AutopilotRunTests.date("2026-12-25T08:00:00Z")

    func notes(_ library: AutopilotLibrary, tabs: [UUID: UUID] = [:], questions: [UUID: String] = [:], working: Set<UUID> = []) -> AutopilotRowNotes {
        AutopilotRowNotes(library: library, tabs: tabs, questions: questions, working: working, calendar: calendar, locale: locale)
    }

    @Test func aRepeatingTasksRowSaysWhenThenWhatIsNew() throws {
        var library = AutopilotLibrary()
        let schedule = AutopilotSchedule(name: "Fares", prompt: "Check fares", timing: .weekly(days: [6], hour: 9, minute: 0), now: now, calendar: calendar)
        library.keep(schedule)
        let url = RepeatTab.url(schedule.id), tab = UUID()
        #expect(RepeatTab.id(fromURL: url) == schedule.id && RepeatTab.id(fromURL: "https://\(schedule.id)") == nil)
        let quiet = try #require(notes(library).note(tab: tab, url: url))
        #expect(quiet.line.contains("Fri") && !quiet.hasDot)
        var run = AutopilotRun(scheduleID: schedule.id, title: "Fares", task: "Check fares", startedAt: now)
        library.record(run)
        #expect(notes(library).note(tab: tab, url: url)?.line == "Waiting for another task")
        #expect(notes(library, working: [run.id]).note(tab: tab, url: url)?.line == "Reading the page")
        run = run.ended(.done, answer: "From 59 euros", at: now)
        library.record(run)
        #expect(notes(library).note(tab: tab, url: url) == .some(notes(library).note(tab: UUID(), url: url)!), "whichever tab shows it")
        #expect(notes(library).note(tab: tab, url: url)?.line == "From 59 euros" && notes(library).note(tab: tab, url: url)?.hasDot == true)
        library.readAll(of: schedule.id)
        #expect(notes(library).note(tab: tab, url: url) == quiet)
        library.record(AutopilotRun(scheduleID: schedule.id, title: "Fares", task: "Check fares", startedAt: now).ended(.missed, problem: .notRunning, at: now))
        #expect(notes(library).note(tab: tab, url: url)?.line == "Missed")
        library.keep(schedule.turned(on: false, now: now, calendar: calendar))
        library.readAll(of: schedule.id)
        #expect(notes(library).note(tab: tab, url: url)?.line == "Paused")
    }

    @Test func aTasksTabSaysItsQuestionAndLetsGoOnceRead() {
        var library = AutopilotLibrary()
        let run = AutopilotRun(title: "Book", task: "Book a table", startedAt: now), tab = UUID(), url = "https://a.example/"
        library.record(run)
        let asks = notes(library, tabs: [run.id: tab], questions: [run.id: "Send this booking?"], working: [run.id]).note(tab: tab, url: url)
        #expect(asks?.line == "Send this booking?" && asks?.hasDot == true)
        #expect(notes(library, tabs: [run.id: tab]).note(tab: UUID(), url: url) == nil, "no other tab says it")
        library.record(run.ended(.done, answer: "Booked", at: now))
        #expect(notes(library, tabs: [run.id: tab]).note(tab: tab, url: url)?.line == "Done")
        library.read(run.id)
        #expect(notes(library, tabs: [run.id: tab]).note(tab: tab, url: url) == nil)
    }
}
