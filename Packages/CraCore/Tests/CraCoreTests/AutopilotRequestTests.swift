import CraCore
import CoreGraphics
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
        #expect(schedule.startURL == nil, "the page in front is only read when the sentence is about it")
        let here = AutopilotRequest(name: "", task: "What is new here", repeats: .daily, page: true)
        #expect(here.schedule(startURL: "https://a.example/", space: nil, now: now, calendar: calendar)?.startURL == "https://a.example/")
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

/// The ready-made repeating task.
struct MorningBriefTests {
    let calendar = AutopilotRunTests.calendar
    let now = AutopilotRunTests.date("2026-12-25T08:00:00Z")

    @Test func itReadsTheFavoritesOnceEach() {
        let favorites = ["https://mail.example.com/inbox", "https://calendar.example.com/", "https://mail.example.com/other", "http://192.168.1.4/",
                         "http://nas.local/", "easel://1", ""]
        #expect(MorningBrief.sites(favorites: favorites) == ["mail.example.com", "calendar.example.com"])
        #expect(MorningBrief.sites(favorites: (1...9).map { "https://s\($0).example.com/" }).count == MorningBrief.siteLimit)
    }

    @Test func withoutASiteThereIsNone() {
        #expect(MorningBrief.schedule(favorites: ["http://localhost:3000/"], space: nil, now: now, calendar: calendar) == nil)
    }

    @Test func itRunsAtEightAndMayOpenItsSites() throws {
        let brief = try #require(MorningBrief.schedule(favorites: ["https://mail.example.com/"], space: nil, now: now, calendar: calendar))
        #expect(brief.timing == .daily(hour: 8, minute: 0) && brief.nextAt == AutopilotRunTests.date("2026-12-26T06:00:00Z"))
        #expect(brief.prompt.contains("Open mail.example.com, one after the other"))
        let kept = try JSONDecoder().decode(AutopilotSchedule.self, from: JSONEncoder().encode(brief))
        #expect(kept == brief && kept.template == .morningBrief)
    }

    @Test func itsTabSaysItIsHere() throws {
        let brief = try #require(MorningBrief.schedule(favorites: ["https://mail.example.com/"], space: nil, now: now, calendar: calendar))
        var library = AutopilotLibrary()
        library.keep(brief)
        var run = AutopilotRun(scheduleID: brief.id, title: brief.name, task: brief.prompt, startedAt: now)
        func note() -> AutopilotRowNotes.Note? {
            AutopilotRowNotes(library: library, tabs: [:], questions: [:], working: [run.id], calendar: calendar).note(tab: UUID(), url: RepeatTab.url(brief.id))
        }
        library.record(run)
        #expect(note()?.mark == .working)
        run = run.ended(.done, answer: "Two events", at: now)
        library.record(run)
        #expect(note()?.line == "Your morning brief is here" && note()?.mark == .news)
        library.readAll(of: brief.id)
        #expect(note()?.mark == AutopilotRowNotes.Mark.none)
    }

    @Test func theBriefMayOpenTheSitesItNames() throws {
        let brief = try #require(MorningBrief.schedule(favorites: ["https://mail.example.com/", "https://news.example.org/a"], space: nil, now: now, calendar: calendar))
        let policy = AutopilotPolicy(task: brief.prompt, startURL: nil)
        #expect(policy.decide(AutopilotAction(.open, text: "https://news.example.org/"), target: nil, pageURL: "https://mail.example.com/") == .free)
        #expect(policy.decide(AutopilotAction(.open, text: "https://other.example.net/x"), target: nil, pageURL: "https://mail.example.com/") != .free)
    }

    @Test func theStandInReadsATimeAsTheToolWould() {
        let timed = AutopilotScript.request(AutopilotRequest.prompt("daily 08:30 done Looked", now: now, calendar: calendar))
        #expect(timed.task == "done Looked" && timed.timing(now: now, calendar: calendar) == .daily(hour: 8, minute: 30))
        #expect(AutopilotScript.request(AutopilotRequest.prompt("check the news", now: now, calendar: calendar)).repeats == .unclear)
    }

    @Test func theAddressesOfItsPages() {
        let id = UUID()
        #expect(RepeatTab.page(fromURL: RepeatTab.url(id)) == .task(id))
        #expect(RepeatTab.page(fromURL: "repeat://new") == .newRepeat && RepeatTab.page(fromURL: "repeat://new-task") == .newTask)
        #expect(RepeatTab.page(fromURL: "repeat://other") == nil && RepeatTab.page(fromURL: "https://new") == nil)
    }
}

struct TaskMarkLookTests {
    @Test func theDotsStandInsideTheirPill() {
        let pill = CGRect(origin: .zero, size: TaskMarkLook.pill), centres = TaskMarkLook.centres
        #expect(centres.count == 3 && centres[1] == CGPoint(x: pill.midX, y: pill.midY))
        #expect(centres.allSatisfy { pill.insetBy(dx: TaskMarkLook.dot, dy: TaskMarkLook.dot).contains($0) })
        #expect(TaskMarkLook.single < pill.height)
    }
}
