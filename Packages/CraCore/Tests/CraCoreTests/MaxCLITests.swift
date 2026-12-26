import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import CraCore

#if os(macOS)
/// Max's requests through a tool, with shell scripts in the tools' place.
@MainActor
struct MaxCLITests {
    /// A folder with one script named like the tool.
    private final class Tools {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("max-cli-tests-\(UUID().uuidString)")
        init(_ name: String? = "claude", _ script: String = "") throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let name { try write(name, script) }
        }
        func write(_ name: String, _ script: String) throws {
            let file = folder.appendingPathComponent(name)
            try Data(("#!/bin/sh\n" + script).utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        func path(_ name: String) -> String { folder.appendingPathComponent(name).path }
        deinit { try? FileManager.default.removeItem(at: folder) }
    }

    private static let answer = #"echo '{"is_error":false,"result":"","structured_output":{"name":"Lisbon Trip"}}'"#

    private func cli(_ tools: Tools, timeout: TimeInterval = 300, now: @escaping () -> Date = Date.init) -> MaxCLI {
        // Holds the tools: their folder goes with them.
        MaxCLI(directories: { [tools.folder.path, "/usr/bin", "/bin"] }, timeout: timeout, api: MaxAPI(keys: MaxKeysInMemory(), transport: NoNetwork()), now: now)
    }

    private func ask(_ cli: MaxCLI, _ prompt: String = "Tabs", depth: MaxCLIRequest.Depth = .quick) async throws -> String {
        try await cli.ask(MaxCLIAnswer.GroupName.self, instructions: "Name it", prompt: prompt, schema: MaxCLIAnswer.GroupName.schema, depth: depth).name
    }

    @Test func nothingRunsUntilAToolIsPicked() throws {
        let cli = cli(try Tools())
        #expect(!cli.isOn && !cli.isReady)
        cli.use(.claude)
        #expect(cli.isOn && cli.isReady)
        cli.use(.codex)
        #expect(cli.isOn && !cli.isReady, "picked, but not on this Mac")
        cli.use(.appleIntelligence)
        #expect(!cli.isOn)
    }

    private struct NoNetwork: MaxAPITransport {
        func lines(for request: URLRequest) async throws -> (status: Int, lines: AsyncThrowingStream<String, Error>) { throw MaxCLIError.offline }
    }

    /// A key makes its provider a choice beside the tools; taking it away ends that.
    @Test func aProviderWithAKeyStandsBesideTheTools() async throws {
        let cli = cli(try Tools())
        cli.use(.claudeAPI)
        #expect(cli.isOn && !cli.isReady)
        #expect(cli.available == [.claude])
        await #expect(throws: MaxCLIError.notInstalled) { try await ask(cli) }
        #expect(cli.problem == .notInstalled)
        try cli.keep("sk-ant-test", for: .claudeAPI, models: [MaxModel(id: "claude-opus-5-6", title: "Claude Opus 5.6")])
        #expect(cli.isReady && cli.problem == nil && cli.models[.claudeAPI]?.count == 1)
        #expect(cli.available == [.claude, .claudeAPI])
        await #expect(throws: MaxCLIError.offline) { try await ask(cli) }
        try cli.remove(.claudeAPI)
        #expect(!cli.isReady && cli.problem == nil && cli.models[.claudeAPI] == nil)
        #expect(cli.engine == .claudeAPI, "the choice is the person's")
    }

    @Test func aToolAnswersAPromptLargerThanAPipe() async throws {
        let tools = try Tools()
        try tools.write("claude", "wc -c > '\(tools.path("size"))'; pwd > '\(tools.path("where"))'; ls -A | wc -l > '\(tools.path("files"))'; \(Self.answer)")
        let cli = cli(tools)
        cli.use(.claude)
        #expect(try await ask(cli, String(repeating: "x", count: 300_000)) == "Lisbon Trip")
        func read(_ name: String) throws -> String {
            try String(contentsOfFile: tools.path(name), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #expect(try read("size") == "300000")
        #expect(try read("files") == "0", "it starts in an empty folder")
        #expect(try !FileManager.default.fileExists(atPath: read("where")), "which goes afterwards")
        #expect(cli.problem == nil)
    }

    @Test func aToolThatReadsNothingStillAnswers() async throws {
        let cli = cli(try Tools("claude", Self.answer))
        cli.use(.claude)
        #expect(try await ask(cli, String(repeating: "x", count: 300_000)) == "Lisbon Trip")
    }

    @Test func aSignedOutToolRestsBackgroundRequestsAndAQuestionStillAsks() async throws {
        let tools = try Tools()
        let count = tools.path("count")
        try tools.write("claude", "echo x >> '\(count)'; echo '{\"is_error\":true,\"result\":\"Please run /login\"}'; exit 1")
        var time = Date(timeIntervalSince1970: 0)
        let cli = cli(tools, now: { time })
        cli.use(.claude)
        func runs() -> Int { ((try? String(contentsOfFile: count, encoding: .utf8)) ?? "").split(separator: "\n").count }
        await #expect(throws: MaxCLIError.signedOut) { try await ask(cli) }
        await #expect(throws: MaxCLIError.signedOut) { try await ask(cli) }
        #expect(runs() == 1 && cli.problem == .signedOut)
        await #expect(throws: MaxCLIError.signedOut) { try await ask(cli, depth: .thorough) }
        #expect(runs() == 2)
        time += MaxCLI.pause + 1
        try tools.write("claude", Self.answer)
        #expect(try await ask(cli) == "Lisbon Trip")
        #expect(cli.problem == nil)
    }

    /// Gemini CLI keeps every conversation in its home and can't be told not to: page text must not stay there.
    @Test func geminiKeepsItsConversationsInAFolderThatGoes() async throws {
        let tools = try Tools("gemini", "cat \"$GEMINI_CLI_HOME/.gemini/settings.json\"; echo chat > \"$GEMINI_CLI_HOME/.gemini/chat\"")
        let real = tools.folder.appendingPathComponent(".gemini")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try Data("signed in".utf8).write(to: real.appendingPathComponent("settings.json"))
        let request = MaxCLIRequest(instructions: "", prompt: "", schema: MaxCLIAnswer.GroupName.schema)
        let result = try await MaxCLIProcess.run(tools.path("gemini"), MaxCLIInvocation(.gemini, request), directories: ["/usr/bin", "/bin"],
                                                 timeout: 300, home: tools.folder.path)
        #expect(result.output == "signed in" && result.status == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: real.path) == ["settings.json"])
    }

    /// Quitting Cra while a tool runs leaves its folder, with what the tool wrote there.
    @Test func foldersOfAnEarlierRunGo() throws {
        let tools = try Tools(nil)
        for name in ["cra-max-11-A", "cra-max-22-B", "cra-max-other", "mine"] {
            try FileManager.default.createDirectory(at: tools.folder.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        MaxCLIProcess.sweep(tools.folder) { $0 == 22 }
        #expect(try FileManager.default.contentsOfDirectory(atPath: tools.folder.path).sorted() == ["cra-max-22-B", "cra-max-other", "mine"])
    }

    @Test(.timeLimit(.minutes(5))) func aToolThatHangsIsStopped() async throws {
        let cli = cli(try Tools("claude", "exec sleep 600"), timeout: 0.3)
        cli.use(.claude)
        await #expect(throws: MaxCLIError.timedOut) { try await ask(cli) }
    }

    @Test(.timeLimit(.minutes(5))) func cancellingStopsTheRunningAndTheWaiting() async throws {
        let cli = cli(try Tools("claude", "exec sleep 600"))
        cli.use(.claude)
        let tasks = (0..<(MaxCLI.maximumRunning + 2)).map { _ in Task { try await ask(cli) } }
        try await Task.sleep(for: .milliseconds(300))
        tasks.forEach { $0.cancel() }
        for task in tasks { await #expect(throws: CancellationError.self) { try await task.value } }
        #expect(cli.problem == nil, "a cancelled request is no failure")
    }

    /// The answer came in full, and something the tool started still holds its output open.
    @Test func anAnswerIsReadWhileAProcessTheToolLeftHoldsItsOutput() async throws {
        let cli = cli(try Tools("claude", "sleep 4 & \(Self.answer)"))
        cli.use(.claude)
        #expect(try await ask(cli) == "Lisbon Trip")
    }

    @Test func onlyAFewRunAtOnceAndAllAnswer() async throws {
        let tools = try Tools()
        let log = tools.path("log")
        try tools.write("claude", "echo + >> '\(log)'; sleep 0.2; echo - >> '\(log)'; \(Self.answer)")
        let cli = cli(tools)
        cli.use(.claude)
        let tasks = (0..<8).map { _ in Task { try await ask(cli) } }
        for task in tasks { #expect(try await task.value == "Lisbon Trip") }
        var now = 0, most = 0
        for line in try String(contentsOfFile: log, encoding: .utf8).split(separator: "\n") {
            now += line == "+" ? 1 : -1
            most = max(most, now)
        }
        #expect(now == 0 && most <= MaxCLI.maximumRunning)
    }
}
#endif
