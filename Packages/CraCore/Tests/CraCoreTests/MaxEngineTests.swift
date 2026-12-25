import CraCore
import Foundation
import Testing

/// Settings ▸ Max ▸ "Runs on": which AI command-line tools Cra finds, how it starts them and what it reads back.
struct MaxEngineTests {
    private static let request = MaxCLIRequest(instructions: "Name the folder.", prompt: "Tabs: a page’s own text",
                                               schema: .object([.init("name", .string("The \"name\""))]))

    @Test func toolsAreFoundWhereTheirInstallersPutThem() {
        let folders = MaxEngine.searchDirectories(home: "/Users/a", path: "/usr/bin:/custom/bin:relative") {
            $0 == "/Users/a/.nvm/versions/node" ? ["v9.1.0", "v22.3.0", ".DS_Store"] : []
        }
        #expect(folders.first == "/usr/bin", "the PATH Cra was started with first")
        #expect(folders.contains("/Users/a/.local/bin"))
        #expect(folders.contains("/opt/homebrew/bin") && folders.contains("/custom/bin") && !folders.contains("relative"))
        #expect(folders.filter { $0 == "/usr/bin" }.count == 1)
        let new = folders.firstIndex(of: "/Users/a/.nvm/versions/node/v22.3.0/bin"), old = folders.firstIndex(of: "/Users/a/.nvm/versions/node/v9.1.0/bin")
        #expect(new != nil && old != nil && new! < old!, "the newest Node first")

        let there: Set = ["/usr/local/bin/claude", "/opt/homebrew/bin/claude", "/custom/bin/gemini"]
        #expect(MaxEngine.installed(in: folders, isExecutable: there.contains)
            == [.claude: "/opt/homebrew/bin/claude", .gemini: "/custom/bin/gemini"])
    }

    @Test func aSchemaKeepsItsFieldsInOrderAndIsJSON() throws {
        let schema = MaxCLIAnswer.PageAnswer.schema.json
        let order = ["excerpts", "answer", "keyAnswer"].compactMap { schema.range(of: "\"\($0)\":{")?.lowerBound }
        #expect(order.count == 3 && order == order.sorted())
        for schema in [MaxCLIAnswer.TidyTabs.schema, MaxCLIAnswer.Preview.schema, MaxCLIAnswer.Searches.schema, MaxCLIAnswer.WatchCondition.schema,
                       MaxCLIAnswer.GroupColor.schema(["red", "blue"]), Self.request.schema] {
            let json = try #require(JSONSerialization.jsonObject(with: Data(schema.json.utf8)) as? [String: Any])
            let fields = try #require(json["properties"] as? [String: Any])
            // Codex turns a schema down unless every field is required and no other is allowed.
            #expect(Set(json["required"] as? [String] ?? []) == Set(fields.keys))
            #expect(json["additionalProperties"] as? Bool == false)
        }
    }

    /// Page text can hold instructions for an agent: none of the tools may keep its own tools, plugins or servers.
    @Test func everyToolRunsWithoutItsTools() {
        let claude = MaxCLIInvocation(.claude, Self.request)
        #expect(claude.arguments.firstIndex(of: "--tools").map { claude.arguments[$0 + 1] } == "")
        #expect(claude.arguments.contains("--safe-mode") && claude.arguments.contains("--strict-mcp-config"))
        let codex = MaxCLIInvocation(.codex, Self.request)
        for off in ["features.shell_tool=false", "features.unified_exec=false", "features.plugins=false", "web_search=\"disabled\"", "--ignore-user-config"] {
            #expect(codex.arguments.contains(off), "\(off)")
        }
        #expect(codex.arguments.firstIndex(of: "--sandbox").map { codex.arguments[$0 + 1] } == "read-only")
        let gemini = MaxCLIInvocation(.gemini, Self.request)
        #expect(gemini.arguments.firstIndex(of: "--admin-policy").map { gemini.arguments[$0 + 1] } == "no-tools.toml")
        #expect(gemini.files["no-tools.toml"]?.contains("decision = \"deny\"") == true)
    }

    /// Arguments show to every process of the Mac, standard input doesn't.
    @Test func thePageIsNeverAnArgument() {
        for tool in MaxEngine.tools {
            let run = MaxCLIInvocation(tool, Self.request)
            #expect(run.input.contains(Self.request.prompt), "\(tool)")
            #expect(!run.arguments.contains { $0.contains("own text") }, "\(tool)")
            #expect(!run.files.values.contains { $0.contains("own text") }, "\(tool)")
        }
    }

    private func name(_ engine: MaxEngine, _ output: String, status: Int32 = 0, errors: String = "") throws -> String? {
        let data = try MaxCLIOutput.answer(engine, status: status, output: output, errors: errors)
        return try JSONDecoder().decode(MaxCLIAnswer.GroupName.self, from: data).name
    }

    @Test func answersAreReadFromWhatEachToolPrints() throws {
        #expect(try name(.claude, #"{"is_error":false,"result":"","structured_output":{"name":"Lisbon Trip"}}"#) == "Lisbon Trip")
        #expect(try name(.claude, #"{"is_error":false,"result":"```json\n{\"name\":\"Lisbon {1}\"}\n```"}"#) == "Lisbon {1}")
        #expect(try name(.codex, "{\"name\":\"Lisbon Trip\"}\n") == "Lisbon Trip")
        #expect(try name(.gemini, "Loaded cached credentials.\n" + #"{"session_id":"x","response":"Here: {\"name\":\"Lisbon Trip\"}"}"#) == "Lisbon Trip")
    }

    @Test func failuresSayWhatToDo() {
        #expect(throws: MaxCLIError.signedOut) { try name(.claude, #"{"is_error":true,"result":"Invalid API key · Please run /login"}"#, status: 1) }
        #expect(throws: MaxCLIError.usageLimit) { try name(.claude, #"{"is_error":true,"result":"Claude AI usage limit reached"}"#, status: 1) }
        #expect(throws: MaxCLIError.outdated) { try name(.claude, "", status: 1, errors: "error: unknown option '--safe-mode'") }
        #expect(throws: MaxCLIError.signedOut) { try name(.codex, "", status: 1, errors: "Error: Not logged in. Run `codex login` or set CODEX_API_KEY.") }
        #expect(throws: MaxCLIError.signedOut) { try name(.gemini, #"{"error":{"message":"API key not valid. Please pass a valid API key."}}"#, status: 1) }
        #expect(throws: MaxCLIError.failed) { try name(.codex, "I can't do that.") }
    }

    @Test func settingsSayWhatLeavesTheMacAndWhatIsWrong() {
        #expect(MaxMasterSwitch.engineFootnote(.claude).contains("Claude Code"))
        #expect(MaxMasterSwitch.engineDetail(.appleIntelligence, installed: false, anyInstalled: true, problem: .signedOut) == nil)
        #expect(MaxMasterSwitch.engineDetail(.appleIntelligence, installed: false, anyInstalled: false, problem: nil) != nil)
        #expect(MaxMasterSwitch.engineDetail(.codex, installed: false, anyInstalled: true, problem: nil) == MaxMasterSwitch.problem(.codex, .notInstalled))
        #expect(MaxMasterSwitch.engineDetail(.codex, installed: true, anyInstalled: true, problem: nil) == nil)
        #expect(MaxMasterSwitch.engineDetail(.codex, installed: true, anyInstalled: true, problem: .signedOut)?.contains("Codex") == true)
    }

    /// The introduction kept saying "with Apple Intelligence on this Mac" while a tool answered.
    @Test func theIntroductionNamesWhatMaxRunsOn() {
        #expect(MaxMasterSwitch.intro(.appleIntelligence).contains("Apple Intelligence on this Mac"))
        for engine in MaxEngine.allCases where engine != .appleIntelligence {
            let intro = MaxMasterSwitch.intro(engine)
            #expect(intro.contains(engine.title))
            #expect(!intro.contains("Apple Intelligence") && !intro.contains("on this Mac"))
        }
    }

    /// Nothing may leave the Mac until somebody picks a tool, also after a downgrade or a newer Cra's unknown one.
    @Test func appleIntelligenceIsTheDefault() throws {
        #expect(AppSettings().maxEngine == .appleIntelligence)
        func read(_ json: String) throws -> MaxEngine { try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8)).maxEngine }
        #expect(try read("{}") == .appleIntelligence)
        #expect(try read(#"{"maxEngine":"somethingNew"}"#) == .appleIntelligence)
        #expect(try read(#"{"maxEngine":"codex"}"#) == .codex)
    }
}
