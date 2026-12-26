import Foundation
import Testing
@testable import CraCore

@Suite("Autopilot's commands and words")
struct AutopilotCommandTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Kyiv")!
        c.firstWeekday = 2
        return c
    }()
    private let locale = Locale(identifier: "en_GB")

    @Test("a saved prompt's command leads back to it, and no other command does")
    func commandIDs() {
        let prompt = SavedPrompt(name: "News", prompt: "Sum up the news")
        #expect(AutopilotCommand.prompt(in: AutopilotCommand.id(prompt)) == prompt.id)
        #expect(AutopilotCommand.prompt(in: AutopilotCommand.start) == nil)
        #expect(AutopilotCommand.prompt(in: "autopilotPrompt:nonsense") == nil)
        #expect(AutopilotCommand.title(prompt) == "Run News")
    }

    @Test("a schedule says when it runs, its days in the week's order")
    func timing() throws {
        let daily = AutopilotWords.timing(.daily(hour: 8, minute: 5), calendar: calendar, locale: locale)
        #expect(daily.hasPrefix("Every day at ") && daily.hasSuffix("8:05"))
        #expect(AutopilotWords.timing(.weekly(days: [1, 2, 6], hour: 18, minute: 0), calendar: calendar, locale: locale) == "Every week on Mon, Fri, Sun at 18:00")
        let at = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 9)))
        let once = AutopilotWords.timing(.once(at), calendar: calendar, locale: locale)
        #expect(once.hasPrefix("Once, 4 Jan 2027") && once.hasSuffix("9:00"))
        #expect(AutopilotWords.weekdays(calendar) == [2, 3, 4, 5, 6, 7, 1])
    }

    @Test("the page's controls are listed with their refs and states, without what fields hold")
    func controls() {
        let rows: [[String: Any]] = [
            ["ref": "e1", "role": "button", "name": "Send\nnow", "disabled": true],
            ["ref": "e2", "role": "checkbox", "name": "Agree", "checked": "false"],
            ["ref": "e3", "role": "textbox", "name": "Name", "value": "Ada", "required": false],
            ["ref": "e4", "role": "checkbox", "name": "News", "checked": false],
            ["role": "StaticText", "name": "Hello"],
        ]
        #expect(AutopilotPage.controls(rows) == """
        e1 button “Send now” (disabled)
        e2 checkbox “Agree”
        e3 textbox “Name”
        e4 checkbox “News” (not checked)
        """)
    }

    /// Asks the stand-in the real question.
    private func scripted(_ task: String, history: [String]) throws -> AutopilotAction {
        let page = AutopilotPage(url: "https://a.example", title: "A", controls: "e1 textbox “Name”\ne2 button “Send”", text: "Name")
        return try AutopilotScript.answer(AutopilotPrompt.prompt(task: task, page: page, history: history, stepsLeft: 40, today: "Friday", nonce: "n1"))
    }

    @Test("the scenarios' stand-in for the AI tool takes the task's steps in turn")
    func script() throws {
        let task = "fill Name = Ada ; click Send ; click Missing ; done All sent"
        #expect(try scripted(task, history: []) == AutopilotAction(.fill, ref: "e1", text: "Ada"))
        #expect(try scripted(task, history: ["Filled in “Name”."]) == AutopilotAction(.click, ref: "e2"))
        #expect(try scripted(task, history: ["a", "b"]).ref == "e0")
        #expect(try scripted(task, history: ["a", "b", "c"]) == AutopilotAction(.done, text: "All sent"))
        #expect(try scripted(task, history: ["a", "b", "c", "d"]).kind == .fail)
        #expect(throws: AutopilotScript.NoStep.self) { try scripted("dance", history: []) }
    }
}
