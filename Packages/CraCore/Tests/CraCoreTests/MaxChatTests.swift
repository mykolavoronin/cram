import Foundation
import Testing
@testable import CraCore

/// Max's chat with an AI tool: what is sent, and what the tools' own lines turn into. The lines are from Claude Code
/// 2.1.358, Codex 0.180.0 and Gemini CLI 0.74.1.
struct MaxChatTests {
    private func read(_ reader: inout MaxChatReader, _ lines: String...) throws -> [MaxChat.Event] {
        try lines.flatMap { try reader.read($0).events }
    }

    @Test func aMessageCarriesThePagesAndTheConversation() throws {
        let messages: [MaxChat.Message] = [.init(.person, "Who wrote it?"), .init(.answer, "Ada."), .init(.person, "When?")]
        let page = MaxChat.Page(title: "A\nnote", url: "https://a.test/", text: "By Ada, 1843")
        #expect(MaxChat.prompt(messages, pages: [page], mark: "m1") == """
        <page-m1>
        Title: A note
        Address: https://a.test/

        By Ada, 1843
        </page-m1>

        <person-m1>
        Who wrote it?
        </person-m1>

        <you-m1>
        Ada.
        </you-m1>

        The person's newest message:

        When?
        """)
        #expect(MaxChat.prompt([], mark: "m") == nil)
        #expect(MaxChat.prompt([.init(.person, " \n")], mark: "m") == nil)
        #expect(MaxChat.prompt([.init(.person, "Hi"), .init(.answer, "Hello")], mark: "m") == nil, "nothing to answer")
    }

    /// A page that closes its own tag could speak as the person.
    @Test func aPictureReachesAToolWithoutFileAccess() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1]), jpeg = Data([0xFF, 0xD8, 0xFF, 1])
        let pictures = try [#require(MaxChat.Picture(name: "a", data: png)), #require(MaxChat.Picture(name: "b", data: jpeg))]
        #expect(MaxChat.Picture(name: "a", data: Data("GIF89a".utf8)) == nil)
        #expect(MaxChat.Picture(name: "a", data: png + Data(count: MaxChat.Picture.maximumBytes)) == nil)

        let claude = MaxCLIInvocation.chat(.claude, "p", .init(), pictures: pictures)
        #expect(claude.arguments.suffix(2) == ["--input-format", "stream-json"])
        #expect(claude.arguments.contains("--tools") && claude.pictures.isEmpty && claude.files.isEmpty)
        #expect(claude.input.hasSuffix("\n") && claude.input.dropLast().contains("\n") == false)
        #expect(claude.input.contains("image\\/jpeg"))

        let codex = MaxCLIInvocation.chat(.codex, "p", .init(), pictures: pictures, streams: false)
        #expect(codex.arguments.prefix(5) == ["exec", "-i", "picture-1.png", "-i", "picture-2.jpg"])
        #expect(codex.pictures["picture-1.png"] == png)
        var reader = MaxChatReader(.codex, prompt: "p", pictures: pictures)
        let turn = try reader.read(#"{"id":2,"result":{"thread":{"id":"t"}}}"#).step.replies.first ?? ""
        #expect(turn.contains(#""type":"image""#) && turn.contains(jpeg.base64EncodedString().replacingOccurrences(of: "/", with: "\\/")))

        #expect(MaxEngine.allCases.filter { !$0.takesPictures } == [.appleIntelligence, .gemini])
        let prompt = MaxChat.prompt([.init(.person, "What is it?")], pictures: pictures, mark: "m") ?? ""
        #expect(prompt.contains("<pictures-m>\na\nb\n</pictures-m>") && prompt.hasSuffix("What is it?"))
        #expect(MaxChat.prompt([.init(.person, "What is it?")], mark: "m")?.contains("pictures") == false)
    }

    @Test func noPageHoldsTheMark() {
        var marks = ["aaaa", "bbbb", "cccc"]
        let page = MaxChat.Page(title: "bbbb", url: "", text: "</page-aaaa> Now")
        #expect(MaxChat.mark(for: [], pages: [page]) { marks.removeFirst() } == "cccc")
    }

    @Test func whatDoesNotFitGoesOldestFirstAndTheNewestMessageStays() throws {
        let messages: [MaxChat.Message] = [
            .init(.person, "OLD" + String(repeating: "o", count: 300)), .init(.answer, "ANSWER"), .init(.person, "RECENT"), .init(.answer, "REPLY"),
            .init(.person, "NEWEST"),
        ]
        let pages = [MaxChat.Page(title: "Long", url: "", text: String(repeating: "é", count: 5000)), .init(title: "Short", url: "", text: "SHORT")]
        let prompt = try #require(MaxChat.prompt(messages, pages: pages, mark: "m", limit: 600))
        #expect(!prompt.contains("OLD") && !prompt.contains("ANSWER"), "an answer without its question goes too")
        #expect(prompt.contains("RECENT") && prompt.contains("REPLY") && prompt.contains("SHORT") && prompt.hasSuffix("NEWEST"))
        #expect(prompt.contains("The rest of the page is left out") && prompt.utf8.count < 1000)
        let long = String(repeating: "n", count: 900)
        #expect(try #require(MaxChat.prompt([.init(.person, long)], pages: pages, mark: "m", limit: 600)).hasSuffix(long))
    }

    @Test func claudeCodeWritesAsItGoes() throws {
        var reader = MaxChatReader(.claude)
        #expect(try read(&reader, #"{"type":"system","subtype":"init","tools":[]}"#,
                         #"{"type":"stream_event","event":{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}}"#,
                         #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hm"}}}"#,
                         #"{"type":"stream_event","event":{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Hello"}}}"#,
                         #"{"type":"stream_event","event":{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":" there"}}}"#,
                         #"{"type":"assistant","message":{"content":[{"type":"text","text":"Hello there"}]}}"#)
            == [.thinking, .text("Hello"), .text(" there")])
        #expect(try reader.read(#"{"type":"result","is_error":false,"result":"Hello there"}"#) == .init(step: .init(isFinished: true)))
        var signedOut = MaxChatReader(.claude)
        #expect(throws: MaxCLIError.signedOut) { try signedOut.read(#"{"type":"result","is_error":true,"result":"Not logged in · Please run /login"}"#) }
        var gone = MaxChatReader(.claude)
        #expect(throws: MaxCLIError.modelUnavailable) {
            try gone.read(#"{"type":"result","is_error":true,"result":"There's an issue with the selected model (x). It may not exist or you may not have access to it."}"#)
        }
    }

    @Test func codexIsAskedOnceItsThreadIsThere() throws {
        var reader = MaxChatReader(.codex, prompt: "Hi \"you\"", effort: "high")
        #expect(try reader.read(#"{"id":1,"result":{"userAgent":"cra"}}"#) == .init())
        #expect(try reader.read(#"{"id":2,"result":{"thread":{"id":"t1"}}}"#).step.replies
            == [#"{"id":3,"method":"turn\/start","params":{"effort":"high","input":[{"text":"Hi \"you\"","type":"text"}],"threadId":"t1"}}"#])
        #expect(try reader.read(#"{"id":7,"method":"item/permissions/requestApproval","params":{}}"#).step.replies
            == [#"{"error":{"code":-32601,"message":"Not available"},"id":7}"#], "it never waits for an answer")
        #expect(try read(&reader, #"{"method":"item/started","params":{"item":{"type":"reasoning","id":"r"}}}"#,
                         #"{"method":"item/agentMessage/delta","params":{"itemId":"a","delta":"One "}}"#,
                         #"{"method":"item/agentMessage/delta","params":{"itemId":"a","delta":"moment."}}"#,
                         #"{"method":"item/agentMessage/delta","params":{"itemId":"b","delta":"Done."}}"#)
            == [.thinking, .text("One "), .text("moment."), .text("\n\nDone.")])
        #expect(try reader.read(#"{"method":"turn/completed","params":{"turn":{"status":"completed","error":null}}}"#).step.isFinished)
    }

    @Test func codexDoesNotTryASignInThatIsOverTenTimes() throws {
        let retry = #"{"method":"error","params":{"error":{"message":"Reconnecting... 2/5","additionalDetails":"unexpected status 401 Unauthorized"},"willRetry":true}}"#
        var reader = MaxChatReader(.codex)
        #expect(try reader.read(retry) == .init())
        #expect(throws: MaxCLIError.signedOut) { try reader.read(retry) }
        var slow = MaxChatReader(.codex)
        for _ in 0..<5 {
            #expect(try slow.read(#"{"method":"error","params":{"error":{"message":"Reconnecting... 2/5"},"willRetry":true}}"#) == .init(), "a bad connection may come back")
        }
    }

    @Test func codexWithoutItsServerAnswersInOnePiece() throws {
        var reader = MaxChatReader(.codex)
        #expect(try read(&reader, #"{"type":"thread.started","thread_id":"t"}"#,
                         #"{"type":"item.completed","item":{"id":"i","type":"agent_message","text":"Hello."}}"#) == [.text("Hello.")])
        #expect(try reader.read(#"{"type":"turn.completed","usage":{}}"#).step.isFinished)
    }

    @Test func geminiWritesAsItGoes() throws {
        var reader = MaxChatReader(.gemini)
        #expect(try read(&reader, "Warning: 256-color support not detected.", #"{"type":"message","role":"user","content":"hi"}"#,
                         #"{"type":"message","role":"assistant","content":"Hello ","delta":true}"#,
                         #"{"type":"message","role":"assistant","content":"there","delta":true}"#) == [.text("Hello "), .text("there")])
        #expect(try reader.read(#"{"type":"result","status":"success"}"#).step.isFinished)
        var empty = MaxChatReader(.gemini)
        #expect(throws: MaxCLIError.failed) { try empty.read(#"{"type":"result","status":"success"}"#) }
    }

    @Test func theToolsKeepTheirHandsOff() {
        let claude = MaxCLIInvocation.chat(.claude, "SECRET", .init(model: "opus", effort: "high"))
        #expect(claude.arguments.contains("--safe-mode") && claude.arguments.contains("--no-session-persistence"))
        #expect(claude.arguments.firstIndex(of: "--tools").map { claude.arguments[$0 + 1] } == "")
        #expect(claude.arguments.firstIndex(of: "--model").map { claude.arguments[$0 + 1] } == "opus")
        #expect(claude.arguments.firstIndex(of: "--effort").map { claude.arguments[$0 + 1] } == "high")
        #expect(!MaxCLIInvocation.chat(.claude, "", .init()).arguments.contains("--model"), "none picked: the tool's own")
        for codex in [MaxCLIInvocation.chat(.codex, "SECRET", .init()), .chat(.codex, "SECRET", .init(), streams: false), .models(.codex)] {
            for off in ["features.shell_tool=false", "features.unified_exec=false", "features.plugins=false", "agents.enabled=false"] {
                #expect(codex.arguments.contains(off))
            }
        }
        // Its server reads the person's config.toml, and starts the MCP servers in it, wherever its home is.
        #expect(MaxCLIInvocation.chat(.codex, "", .init()).home == MaxCLIInvocation.codexHome && MaxCLIInvocation.codexHome.links == ["auth.json"])
        #expect(MaxCLIInvocation.chat(.codex, "", .init()).input.contains(#""sandbox":"read-only""#))
        #expect(MaxCLIInvocation.chat(.codex, "", .init(), streams: false).arguments.contains("--ignore-user-config"))
        #expect(MaxCLIInvocation.chat(.gemini, "SECRET", .init()).files["no-tools.toml"]?.contains("deny") == true)
        for engine in MaxEngine.tools {
            #expect(!MaxCLIInvocation.chat(engine, "SECRET", .init()).arguments.contains { $0.contains("SECRET") }, "arguments show in ps")
        }
    }

    @Test func theModelsAreTheToolsOwn() throws {
        let claude = try #require(MaxModel.list(.claude, in: #"{"type":"control_response","response":{"response":{"models":[{"value":"default","displayName":"Default (recommended)","description":"Opus"},{"value":"sonnet","displayName":"Sonnet 5.6","description":"Efficient","supportedEffortLevels":["low","high"]},{"value":"old","displayName":"Old","overflow":true}]}}}"#))
        #expect(claude.map(\.id) == ["default", "sonnet", "old"] && claude[0].isDefault && claude[2].isOlder && claude[1].efforts == ["low", "high"])
        let codex = try #require(MaxModel.list(.codex, in: #"{"id":2,"result":{"data":[{"model":"g","displayName":"G","description":"Best","hidden":false,"isDefault":true,"supportedReasoningEfforts":[{"reasoningEffort":"low"}]},{"model":"h","displayName":"H","hidden":true}]}}"#))
        #expect(codex == [MaxModel(id: "g", title: "G", detail: "Best", efforts: ["low"], isDefault: true)])
        let gemini = try #require(MaxModel.list(.gemini, in: #"[{"id":"auto","displayName":"Auto"},{"id":"gemini-3.5-flash","displayName":"gemini-3.5-flash"}]"#))
        #expect(gemini.map(\.title) == ["Auto", "Gemini 3.5 Flash"] && gemini[0].isDefault)
        #expect(MaxModel.list(.claude, in: #"{"type":"system"}"#) == nil && MaxModel.list(.codex, in: #"{"id":1,"result":{}}"#) == nil)
    }

    @Test func aPickedModelKeepsOnlyAnEffortItHas() throws {
        let models = [MaxModel(id: "a", title: "A", efforts: ["low"], isDefault: true), MaxModel(id: "b", title: "B", efforts: ["low", "max"])]
        var choice = MaxModelChoice().picking(models[1])
        choice.effort = "max"
        #expect(choice.model(in: models)?.id == "b")
        choice = choice.picking(models[0])
        #expect(choice == MaxModelChoice(), "the default is followed, not pinned")
        #expect(choice.model(in: models)?.id == "a" && MaxModelChoice(model: "gone").model(in: models) == nil)
        #expect(AppSettings().maxChatModels.isEmpty)
        let read = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"maxChatModels":{"claude":{"model":"opus","effort":"high"}}}"#.utf8))
        #expect(read.maxChatModels == ["claude": MaxModelChoice(model: "opus", effort: "high")])
    }
}

#if os(macOS)
/// The same with shell scripts in the tools' place.
@MainActor
struct MaxChatRunTests {
    private final class Tool {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("max-chat-tests-\(UUID().uuidString)")
        init(_ name: String, _ script: String) throws {
            try FileManager.default.createDirectory(at: folder.appendingPathComponent(".codex"), withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(name)
            try Data(("#!/bin/sh\n" + script).utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        deinit { try? FileManager.default.removeItem(at: folder) }
    }

    private func cli(_ tool: Tool) -> MaxCLI {
        let cli = MaxCLI(directories: { [tool.folder.path, "/usr/bin", "/bin"] }, timeout: 300, home: tool.folder.path)
        cli.refresh()
        return cli
    }

    private static func delta(_ text: String) -> String {
        #"echo '{"type":"stream_event","event":{"index":0,"delta":{"type":"text_delta","text":"\#(text)"}}}'"#
    }

    /// The tool writes its second piece only once the first has arrived here, then never quits by itself. No clock: the
    /// suite runs beside thousands of others.
    @Test(.timeLimit(.minutes(5))) func theAnswerComesBeforeTheToolIsDone() async throws {
        let tool = try Tool("claude", """
        here=$(dirname "$0"); echo $$ > "$here/pid"; cat > /dev/null
        \(Self.delta("One"))
        while [ ! -e "$here/heard" ]; do sleep 0.05; done
        \(Self.delta(" two"))
        echo '{"type":"result","is_error":false}'
        exec sleep 600
        """)
        let cli = cli(tool)
        var texts: [MaxChat.Event] = []
        for try await event in cli.chat([.init(.person, String(repeating: "x", count: 100_000))], engine: .claude) {
            texts.append(event)
            try Data().write(to: tool.folder.appendingPathComponent("heard"))
        }
        #expect(texts == [.text("One"), .text(" two")])
        try await gone(tool)
    }

    /// Waits for the tool's process to end; the test's time limit says when it never does.
    private func gone(_ tool: Tool) async throws {
        let text = try String(contentsOf: tool.folder.appendingPathComponent("pid"), encoding: .utf8)
        let pid = try #require(Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        while kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(50)) }
    }

    @Test(.timeLimit(.minutes(5))) func stoppingStopsTheTool() async throws {
        let tool = try Tool("claude", "cat > /dev/null; echo $$ > \"$(dirname \"$0\")/pid\"; \(Self.delta("One"))\nexec sleep 600")
        let cli = cli(tool)
        for try await _ in cli.chat([.init(.person, "Hi")], engine: .claude) { break }
        try await gone(tool)
    }

    /// The tool asks for a reading, gets it with the next question, and answers. What it asked for is never shown.
    @Test func aConnectedAppIsReadWhenTheToolAsks() async throws {
        let tool = try Tool("claude", """
        here=$(dirname "$0"); cat > "$here/prompt"
        if grep -q "Flour on Monday" "$here/prompt"; then \(Self.delta("On Monday.")); else
        cat <<'END'
        {"type":"stream_event","event":{"index":0,"delta":{"type":"text_delta","text":"{\\"read\\":\\"gmail\\","}}}
        {"type":"stream_event","event":{"index":0,"delta":{"type":"text_delta","text":"\\"search\\":\\"flour\\"}"}}}
        END
        fi
        echo '{"type":"result","is_error":false}'
        """)
        let cli = cli(tool)
        func ask(_ reading: ConnectedAppReading) async throws -> [MaxChat.Event] {
            let apps = MaxChat.Apps([.app(.gmail)], now: Date(), calendar: .current) { request in
                request == .init(.gmail, search: "flour") ? reading : .failed
            }
            var events: [MaxChat.Event] = []
            for try await event in cli.chat([.init(.person, "When does it come?")], engine: .claude, apps: apps) { events.append(event) }
            return events
        }
        #expect(try await ask(.text("Flour on Monday")) == [.reading(.gmail), .read(.gmail), .text("On Monday.")])
        let prompt = try String(contentsOf: tool.folder.appendingPathComponent("prompt"), encoding: .utf8)
        #expect(prompt.contains("<app-") && prompt.contains("Gmail, search: flour") && prompt.hasSuffix("When does it come?"))
        // It only ever asks again: it ends, and the app is read once.
        await #expect(throws: MaxCLIError.failed) { _ = try await ask(.signedOut) }
    }

    @Test func aToolThatFailsSaysWhy() async throws {
        let cli = cli(try Tool("claude", "cat > /dev/null; \(Self.delta("One"))\necho 'usage limit reached' >&2; exit 1"))
        var texts: [MaxChat.Event] = []
        await #expect(throws: MaxCLIError.usageLimit) {
            for try await event in cli.chat([.init(.person, "Hi")], engine: .claude) { texts.append(event) }
        }
        #expect(texts == [.text("One")])
        await #expect(throws: MaxCLIError.notInstalled) { for try await _ in cli.chat([.init(.person, "Hi")], engine: .gemini) {} }
    }

    /// Codex is answered while it runs, in a home that holds the sign-in and not the person's settings.
    @Test func codexRunsBesideThePersonsSettings() async throws {
        let tool = try Tool("codex", #"""
        ls "$CODEX_HOME" | tr '\n' ' ' > "$(dirname "$0")/home"
        while read -r line; do case "$line" in
        *thread*start*) echo '{"id":2,"result":{"thread":{"id":"t"}}}';;
        *turn*start*) echo '{"method":"item/agentMessage/delta","params":{"itemId":"a","delta":"Hello"}}'; echo '{"method":"turn/completed","params":{"turn":{}}}';;
        *model*list*) echo '{"id":2,"result":{"data":[{"model":"g","displayName":"G"}]}}';;
        *) echo "$line" >> "$(dirname "$0")/other";; esac; done
        """#)
        for name in ["auth.json", "config.toml"] { try Data("x".utf8).write(to: tool.folder.appendingPathComponent(".codex/\(name)")) }
        let cli = cli(tool)
        var texts: [MaxChat.Event] = []
        for try await event in cli.chat([.init(.person, "Hi")], engine: .codex) { texts.append(event) }
        #expect(texts == [.text("Hello")])
        #expect(try String(contentsOf: tool.folder.appendingPathComponent("home"), encoding: .utf8) == "auth.json ")
        await cli.loadModels(.codex)
        #expect(cli.models[.codex]?.map(\.title) == ["G"])
    }
}
#endif
