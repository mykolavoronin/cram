import CraCore
import Foundation
import Testing

/// Cram's chat (not in Arc; after Dia's): its address and file, the pages that go along, and when the bar offers to ask.
struct ChatTests {
    let id = UUID(uuidString: "A0000000-0000-0000-0000-00000000000C")!

    @Test func theAddressAndTheFileNameTheChat() {
        #expect(Chat.url(id) == "chat://A0000000-0000-0000-0000-00000000000C")
        #expect(Chat.id(fromURL: Chat.url(id)) == id)
        #expect(Chat.id(fromURL: "https://example.com/") == nil)
        #expect(Chat.id(fromFileName: Chat.fileName(id)) == id)
        #expect(Chat.id(fromFileName: "\(id.uuidString).json.bak") == nil)
    }

    @Test func itsFirstQuestionIsItsTitle() {
        var chat = Chat(id: id)
        #expect(chat.title == "New Chat")
        let blank = chat.ask("  \n"), asked = chat.ask("  Is it raining?\nIn Oslo ")
        #expect(!blank && asked)
        #expect(chat.title == "Is it raining?")
        chat.ask(String(repeating: "a", count: 200))
        #expect(chat.title == "Is it raining?")
    }

    @Test func aQuestionWaitsUntilSomethingAnswersIt() {
        var chat = Chat(id: id)
        #expect(chat.messages == nil)
        chat.ask("Why?")
        #expect(chat.messages == [.init(.person, "Why?")])
        chat.answer(" \n", seconds: 1)
        #expect(chat.messages != nil, "an empty answer leaves the question to be tried again")
        chat.answer("Because.", seconds: 1, stopped: true)
        #expect(chat.messages == nil)
        #expect(chat.turns.last?.stopped == true)
        chat.answer("Twice.", seconds: 1)
        #expect(chat.turns.count == 2)
        chat.dropLastAnswer()
        #expect(chat.messages == [.init(.person, "Why?")])
        chat.dropLastAnswer()
        #expect(chat.turns.count == 1)
    }

    /// What Cram saves in `Chats/<id>.json`, and a file from a version that knew less or more.
    @Test func itsFileKeepsItAndReadsOlderAndNewerOnes() throws {
        var chat = Chat(id: id, reads: .allTabs, tab: id)
        chat.ask("Why?", pages: ["Oslo"], at: Date(timeIntervalSinceReferenceDate: 800_000_000))
        chat.answer("Because.", seconds: 3, apps: [.gmail])
        #expect(try JSONDecoder().decode(Chat.self, from: JSONEncoder().encode(chat)) == chat)
        let short = Data(#"{"id":"\#(id.uuidString)","reads":"later","turns":[{"role":"person","text":"Hi","apps":["gmail","fax"]}]}"#.utf8)
        let read = try JSONDecoder().decode(Chat.self, from: short)
        #expect(read.reads == .page && read.tab == nil)
        #expect(read.turns.map(\.text) == ["Hi"] && read.turns[0].date == nil && read.turns[0].apps == [.gmail])
    }

    @Test func aLongAnswerSaysHowLongItTook() {
        #expect(Chat.worked(nil) == nil)
        #expect(Chat.worked(1.4) == nil)
        #expect(Chat.worked(4.4) == "Worked for 4 seconds")
        #expect(Chat.worked(74)?.hasPrefix("Worked for 1") == true && Chat.worked(74) != "Worked for 74 seconds")
    }

    // MARK: Autopilot tasks

    private let day = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func aTaskIsAQuestionItsEndAnswersWithTheSteps() throws {
        var chat = Chat(id: id), run = AutopilotRun(title: "Book", task: "Book it", startedAt: day)
        run.steps = [.init(text: "Opened a.com"), .init(text: "Clicked Send", approved: true)]
        chat.give(" Book it\n", run: run.id, at: day)
        #expect(chat.title == "Book it" && chat.openRun == run.id)
        let early = chat.report(run), other = chat.report(AutopilotRun(title: "", task: "x", startedAt: day).ended(.done, answer: "No", at: day))
        #expect(!early && !other, "only its own run, once it is over, answers it")
        let told = chat.report(run.ended(.done, answer: "Booked.", worked: 14, at: day)), again = chat.report(run.ended(.done, answer: "Twice", at: day))
        #expect(told && !again && chat.openRun == nil && chat.turns.count == 2)
        #expect(chat.turns[1].text == "Booked." && chat.turns[1].seconds == 14 && chat.turns[1].steps == run.steps)
        #expect(try JSONDecoder().decode(Chat.self, from: JSONEncoder().encode(chat)) == chat)
    }

    @Test func aTaskThatDidNotFinishSaysWhy() {
        func said(_ outcome: AutopilotOutcome, _ problem: AutopilotProblem? = nil, _ answer: String = "") -> Chat.Turn? {
            var chat = Chat(id: id)
            let run = AutopilotRun(title: "", task: "Do it", startedAt: day)
            chat.give("Do it", run: run.id, at: day)
            chat.report(run.ended(outcome, problem: problem, answer: answer, at: day))
            return chat.turns.last
        }
        #expect(said(.failed, .gaveUp, "No such page.")?.text == AutopilotWords.problem(.gaveUp) + "\n\nNo such page.")
        #expect(said(.interrupted)?.text == AutopilotWords.outcome(.interrupted))
        #expect(said(.done)?.text == AutopilotWords.outcome(.done), "never an empty answer")
        #expect(said(.stopped)?.stopped == true && said(.stopped)?.text == "")
    }

    @Test func aTaskGivenAgainTakesThePlaceOfOneThatNeverEnded() {
        var chat = Chat(id: id)
        chat.ask("Why?")
        #expect(chat.openRun == nil, "a question is no task")
        chat.answer("Because.", seconds: 1)
        let second = UUID()
        chat.give("Do it", run: UUID(), at: day)
        chat.give("Do it", run: second, at: day)
        #expect(chat.turns.map(\.text) == ["Why?", "Because.", "Do it"] && chat.openRun == second)
    }

    @Test func onlyThePagesPickedGoAlong() {
        func tab(_ n: Int, _ url: String) -> ChatPages.Tab { .init(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(n)")!, url: url, title: "T\(n)") }
        let page = tab(1, "https://a.com/"), note = tab(2, Note.url(UUID())), chat = tab(5, Chat.url(UUID())), other = tab(3, "https://b.com/"), home = tab(4, "https://c.com/")
        let open = [page, note, other]
        #expect(ChatPages.read(.nothing, beside: [page], home: home, open: open).isEmpty)
        #expect(ChatPages.read(.page, beside: [note, chat, page], home: nil, open: open) == [note, page], "all of its tab, but not itself")
        #expect(ChatPages.read(.page, beside: [], home: home, open: open) == [home])
        #expect(ChatPages.read(.page, beside: [], home: nil, open: open).isEmpty, "never a page the chat isn't beside")
        #expect(ChatPages.read(.allTabs, beside: [other], home: nil, open: open) == [other, page, note])
        let many = (0..<40).map { _ in ChatPages.Tab(id: UUID(), url: "https://d.com/", title: "") }
        #expect(ChatPages.read(.allTabs, beside: [], home: nil, open: many).count == ChatPages.limit)
        #expect(ChatPages.label([]) == nil)
        #expect(ChatPages.label([page]) == "T1")
        #expect(ChatPages.label([page, other]) == "2 tabs")
    }

    /// An empty chat names the one page or note it reads (Elena's recording of Dia, 25 Dec 2026).
    @Test func anEmptyChatNamesWhatItReads() {
        func tab(_ title: String) -> ChatPages.Tab { .init(id: UUID(), url: "https://a.com/", title: title) }
        #expect(ChatPages.greeting([]) == "What’s on your mind?")
        #expect(ChatPages.greeting([tab("Lisbon plan")]) == "Ask about Lisbon plan")
        #expect(ChatPages.greeting([tab("a"), tab("b")]) == "Ask about what you’re reading")
        let long = ChatPages.greeting([tab(String(repeating: "word ", count: 40))])
        #expect(long.count < 64 && long.hasSuffix("word…"))
    }

    @Test func aChatNeverPicksACompanyByItself() {
        let both: Set<MaxEngine> = [.claude, .codex]
        #expect(ChatEngine.pick(chosen: nil, max: .appleIntelligence, installed: both) == nil)
        #expect(ChatEngine.pick(chosen: nil, max: .codex, installed: both) == .codex)
        #expect(ChatEngine.pick(chosen: .claude, max: .codex, installed: both) == .claude)
        #expect(ChatEngine.pick(chosen: .gemini, max: .codex, installed: both) == .codex)
        #expect(ChatEngine.pick(chosen: .gemini, max: .appleIntelligence, installed: both) == nil)
    }

    @Test(arguments: ["is this museum open on Monday?", "summarize this page", "how do I keep basil alive indoors",
                      "чому небо синє вдень і ні?", "Explain quantum tunnelling"])
    func theBarAsks(_ text: String) {
        #expect(ChatAsk.rowIndex(query: text, looksLikeURL: false, canAnswer: true, rowCount: 5) == 0)
        #expect(ChatAsk.rowIndex(query: text, looksLikeURL: false, canAnswer: false, rowCount: 5) == nil)
    }

    @Test(arguments: ["how tall", "is it", "red shoes", "what a wonderful world"])
    func theBarSearchesFirst(_ text: String) {
        #expect(ChatAsk.rowIndex(query: text, looksLikeURL: false, canAnswer: true, rowCount: 5) == 2)
        #expect(ChatAsk.rowIndex(query: text, looksLikeURL: false, canAnswer: true, rowCount: 1) == 1)
    }

    @Test(arguments: ["", "  ", "github", "?", "explain", "why?"])
    func aWordAloneIsNoQuestion(_ text: String) {
        #expect(ChatAsk.rowIndex(query: text, looksLikeURL: false, canAnswer: true, rowCount: 5) == nil)
    }

    @Test func anAddressIsOpened() {
        #expect(ChatAsk.rowIndex(query: "what is a.com?", looksLikeURL: true, canAnswer: true, rowCount: 5) == nil)
    }
}

struct ChatRevealTests {
    @Test func theEdgeWaitsForMoreAndRunsOutAtTheEnd() {
        var reveal = ChatReveal()
        for _ in 0..<600 { reveal.advance(1.0 / 60, length: 100, finished: false) }
        #expect(reveal.edge == 100)
        #expect(!reveal.isDone(length: 100))
        #expect(reveal.alpha(at: 0) == 1)
        #expect(reveal.alpha(at: 99) < 0.1)
        for _ in 0..<60 { reveal.advance(1.0 / 60, length: 100, finished: true) }
        #expect(reveal.isDone(length: 100))
        #expect(reveal.alpha(at: 99) == 1)
        #expect(ChatReveal.whole(100).isDone(length: 100))
    }

    @Test func aBurstIsCaughtUpWithAndAStallIsNoJump() {
        var burst = ChatReveal()
        for _ in 0..<120 { burst.advance(1.0 / 60, length: 5000, finished: false) }
        #expect(burst.edge > 4800)
        var stall = ChatReveal()
        stall.advance(30, length: 100_000, finished: false)
        #expect(stall.edge < 100_000 / 4)
        let before = stall
        stall.advance(-1, length: 100_000, finished: false)
        #expect(stall == before)
    }

    @Test func aWordIsLaidOutWhole() {
        var reveal = ChatReveal()
        #expect(reveal.laidOut("") == 0)
        reveal.advance(0.08, length: 10, finished: false)
        #expect(reveal.edge > 6 && reveal.edge < 8)
        #expect(reveal.laidOut("Hello wonderful world" as NSString) == 15)
        #expect(reveal.laidOut("Hello" as NSString) == 5)
        #expect(reveal.fading(15) == 0..<15)
        #expect(ChatReveal.whole(15).fading(15).isEmpty)
    }
}

struct ChatMarkdownTests {
    typealias M = ChatMarkdown

    @Test func blocks() {
        #expect(M.blocks("# Oslo\nA city\nby a fjord.\n\n- One\n  - Two\n3. Three\n> Said\n---") == [
            .heading(1, [.init("Oslo")]), .paragraph([.init("A city\nby a fjord.")]),
            .item(mark: "•", depth: 0, [.init("One")]), .item(mark: "•", depth: 1, [.init("Two")]),
            .item(mark: "3.", depth: 0, [.init("Three")]), .quote([.init("Said")]), .rule,
        ])
        #expect(M.blocks("").isEmpty)
        #expect(M.blocks("#hashtag") == [.paragraph([.init("#hashtag")])])
        #expect(M.blocks("- One\n  more") == [.item(mark: "•", depth: 0, [.init("One"), .init("\n"), .init("more")])])
    }

    @Test func codeKeepsItsLines() {
        #expect(M.blocks("```swift\nlet a = 1\n\n  **b**\n```\nEnd") == [.code("let a = 1\n\n  **b**"), .paragraph([.init("End")])])
        #expect(M.blocks("```\nstill going") == [.code("still going")], "a block still being written is code already")
    }

    @Test func tables() {
        #expect(M.blocks("| A | B |\n|---|:-:|\n| 1 | **2** |\n| 3 |") == [
            .table([[[.init("A")], [.init("B")]], [[.init("1")], [.init("2", bold: true)]], [[.init("3")], []]]),
        ])
    }

    @Test func styles() {
        #expect(M.spans("a **b** *c* `d*` ~~e~~") == [.init("a "), .init("b", bold: true), .init(" "), .init("c", italic: true),
                                                       .init(" "), .init("d*", code: true), .init(" "), .init("e", struck: true)])
        #expect(M.spans("snake_case_name and 3 * 4") == [.init("snake_case_name and 3 * 4")])
        #expect(M.spans(#"\*not\*"#) == [.init("*not*")])
    }

    /// While an answer is written its last mark is often still open: it styles what is there, and never shows.
    @Test func openMarksDontShow() {
        #expect(M.spans("so **bo") == [.init("so "), .init("bo", bold: true)])
        #expect(M.spans("so `co") == [.init("so "), .init("co", code: true)])
        #expect(M.spans("so *") == [.init("so ")])
        #expect(M.spans("see [Oslo](https://os") == [.init("see Oslo")])
    }

    /// An answer is written from pages anyone can write: its links open web pages and nothing else.
    @Test func linksOpenOnlyWebPages() {
        #expect(M.spans("[a](https://a.com/x)") == [.init("a", link: "https://a.com/x")])
        #expect(M.spans("at https://a.com/x.") == [.init("at "), .init("https://a.com/x", link: "https://a.com/x"), .init(".")])
        for bad in ["file:///etc/passwd", "javascript:alert(1)", "cra://debug", "/x", ""] {
            #expect(M.spans("[a](\(bad))").allSatisfy { $0.link == nil })
        }
        #expect(M.spans("[1] and [x]") == [.init("[1] and [x]")])
    }
}
