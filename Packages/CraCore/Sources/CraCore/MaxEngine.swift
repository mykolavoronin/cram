import Foundation

/// What answers Max's requests (Settings ▸ Max ▸ "Runs on"): the Mac's own Apple Intelligence model, an AI command-line
/// tool the person has installed and signed in to, or a provider's API with the person's own key or ChatGPT plan
/// (`MaxAPI`). Apple Intelligence is the default, so nothing leaves the Mac until somebody picks another. `MaxCLI` runs
/// the picked one on the Mac; the iPhone, which has no command-line tools, uses `MaxAPI` alone.
public enum MaxEngine: String, Codable, CaseIterable, Sendable {
    case appleIntelligence, claude, codex, gemini, claudeAPI, openAIAPI, geminiAPI, chatGPT

    /// The command's name, nil for one that isn't a command-line tool.
    public var command: String? {
        switch self {
        case .appleIntelligence, .claudeAPI, .openAIAPI, .geminiAPI, .chatGPT: nil
        case .claude: "claude"
        case .codex: "codex"
        case .gemini: "gemini"
        }
    }

    /// A product's name, the same in every language.
    public var title: String {
        switch self {
        case .appleIntelligence: "Apple Intelligence"
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .gemini: "Gemini CLI"
        case .claudeAPI: "Claude API"
        case .openAIAPI: "OpenAI API"
        case .geminiAPI: "Gemini API"
        case .chatGPT: "ChatGPT"
        }
    }

    public static let tools: [MaxEngine] = allCases.filter { $0.command != nil }
    /// Whether a chat can show it a picture. Gemini CLI only takes one through its own file reading, which stays off.
    public var takesPictures: Bool { self != .appleIntelligence && self != .gemini }
    /// The ones Cra asks over the network itself, with a key.
    public static let keyed: [MaxEngine] = [.claudeAPI, .openAIAPI, .geminiAPI]
    /// Cra asks its provider itself, with a key or a sign-in it keeps in the Keychain.
    public var isAPI: Bool { self == .chatGPT || Self.keyed.contains(self) }

    /// The PATH Cra was started with, then where the tools' installers put them, the newest Node version of a version manager first. An app started from the
    /// Dock has only the system's PATH, not the shell's, so Cra looks in these itself. `contents` lists a folder.
    public static func searchDirectories(home: String, path: String?, contents: (String) -> [String]) -> [String] {
        func versions(_ folder: String, _ rest: String) -> [String] {
            contents(folder).filter { !$0.hasPrefix(".") }
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(folder)/\($0)/\(rest)" }
        }
        let fixed = ["\(home)/.local/bin", "\(home)/.claude/local", "/opt/homebrew/bin", "/usr/local/bin",
                     "\(home)/.npm-global/bin", "\(home)/.bun/bin", "\(home)/.volta/bin", "\(home)/Library/pnpm",
                     "\(home)/.local/share/mise/shims", "\(home)/.asdf/shims", "\(home)/n/bin", "/opt/local/bin"]
        let managed = versions("\(home)/.nvm/versions/node", "bin")
            + versions("\(home)/.local/share/fnm/node-versions", "installation/bin")
            + versions("\(home)/Library/Application Support/fnm/node-versions", "installation/bin")
        let system = (path ?? "").split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
        var seen = Set<String>()
        return (system + fixed + managed + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).filter { seen.insert($0).inserted }
    }

    /// The tools found in `directories`, each at its first place.
    public static func installed(in directories: [String], isExecutable: (String) -> Bool) -> [MaxEngine: String] {
        var found: [MaxEngine: String] = [:]
        for tool in tools {
            found[tool] = directories.lazy.map { "\($0)/\(tool.command!)" }.first(where: isExecutable)
        }
        return found
    }
}

/// A model a tool offers, as the tool itself lists them (`MaxCLI.loadModels`): no list of ours goes out of date.
public struct MaxModel: Equatable, Identifiable, Sendable {
    /// What the tool is started with.
    public let id: String
    public let title: String
    /// The tool's own line about it, empty when it has none.
    public let detail: String
    /// How hard it can think, least first, in the tool's words ("low", "medium", "high"…). Empty: no choice.
    public let efforts: [String]
    /// The tool's own pick.
    public let isDefault: Bool
    /// The tool keeps it for those who ask: an earlier version.
    public let isOlder: Bool

    public init(id: String, title: String, detail: String = "", efforts: [String] = [], isDefault: Bool = false, isOlder: Bool = false) {
        self.id = id
        self.title = title
        self.detail = detail
        self.efforts = efforts
        self.isDefault = isDefault
        self.isOlder = isOlder
    }
}

/// The model and effort picked for one tool. Nil follows the tool's own default, also when that changes.
public struct MaxModelChoice: Codable, Hashable, Sendable {
    public var model: String?
    public var effort: String?

    public init(model: String? = nil, effort: String? = nil) {
        self.model = model
        self.effort = effort
    }

    /// The model this stands for in `models`, nil when the tool no longer offers it.
    public func model(in models: [MaxModel]) -> MaxModel? {
        models.first { model == nil ? $0.isDefault : $0.id == model }
    }

    /// The choice after picking `new`: an effort it doesn't have goes back to its own.
    public func picking(_ new: MaxModel) -> MaxModelChoice {
        MaxModelChoice(model: new.isDefault ? nil : new.id, effort: effort.flatMap { new.efforts.contains($0) ? $0 : nil })
    }
}

/// The shape of an answer, as the tools' JSON Schema. Fields keep their order, which the model writes them in, so a field
/// that prepares another comes first. Every field is required and nothing else is allowed, as Codex demands; an optional
/// one may be null.
public indirect enum MaxSchema: Equatable, Sendable {
    case string(String)
    case optionalString(String)
    case boolean(String)
    case integer(String)
    case choice([String], String)
    case array(MaxSchema, String)
    case object([Field])

    public struct Field: Equatable, Sendable {
        public let name: String
        public let schema: MaxSchema
        public init(_ name: String, _ schema: MaxSchema) { self.name = name; self.schema = schema }
    }

    /// Written by hand: a dictionary would lose the fields' order.
    public var json: String {
        func q(_ s: String) -> String {
            (try? JSONEncoder().encode(s)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        }
        func typed(_ type: String, _ about: String) -> String { "{\"type\":\(type),\"description\":\(q(about))}" }
        switch self {
        case .string(let about): return typed("\"string\"", about)
        case .optionalString(let about): return typed("[\"string\",\"null\"]", about)
        case .boolean(let about): return typed("\"boolean\"", about)
        case .integer(let about): return typed("\"integer\"", about)
        case .choice(let values, let about):
            return "{\"type\":\"string\",\"enum\":[\(values.map(q).joined(separator: ","))],\"description\":\(q(about))}"
        case .array(let item, let about):
            return "{\"type\":\"array\",\"items\":\(item.json),\"description\":\(q(about))}"
        case .object(let fields):
            return "{\"type\":\"object\",\"properties\":{" + fields.map { "\(q($0.name)):\($0.schema.json)" }.joined(separator: ",")
                + "},\"required\":[\(fields.map { q($0.name) }.joined(separator: ","))],\"additionalProperties\":false}"
        }
    }
}

/// One question for a tool.
public struct MaxCLIRequest: Equatable, Sendable {
    /// `quick`: a name, a title, a color, made by the tool's fast model. `thorough`: an answer somebody reads (Ask on Page).
    public enum Depth: Sendable { case quick, thorough }

    public let instructions: String
    public let prompt: String
    public let schema: MaxSchema
    public let depth: Depth

    public init(instructions: String, prompt: String, schema: MaxSchema, depth: Depth = .quick) {
        self.instructions = instructions
        self.prompt = prompt
        self.schema = schema
        self.depth = depth
    }
}

/// How a tool is started for one request. These tools are agents that can read files and run commands, and a request holds
/// page text, which anybody can write. So each runs with its own tools off, without the person's plugins and MCP servers,
/// in an empty folder, and only its text comes back. The page goes through standard input: arguments show in `ps`.
public struct MaxCLIInvocation: Equatable, Sendable {
    public let arguments: [String]
    public let input: String
    /// Written into the empty folder the tool runs in.
    public let files: [String: String]
    public let environment: [String: String]
    /// A tool that keeps every conversation and has no switch for it gets a home of its own in that folder.
    public let home: Home?
    /// The tool is answered while it runs, so its input stays open.
    var keepsInputOpen = false
    /// Pictures beside `files`, for a tool that is given them by name.
    var pictures: [String: Data] = [:]

    /// The variable that names the tool's home, its folder there, and the person's files it needs from the real one: the
    /// sign-in and the settings that say which one it is. `namesFolder`: the variable holds the folder itself.
    public struct Home: Equatable, Sendable {
        public let variable: String
        public let folder: String
        public let links: [String]
        public var namesFolder = false
    }

    init(arguments: [String], input: String, files: [String: String] = [:], environment: [String: String] = [:], home: Home? = nil) {
        self.arguments = arguments
        self.input = input
        self.files = files
        self.environment = environment
        self.home = home
    }

    // What a chat (MaxChat) needs switched off as well.
    static let claudeAlone = ["--safe-mode", "--tools", "", "--strict-mcp-config", "--disable-slash-commands", "--no-session-persistence"]
    /// No commands, plugins, helpers of its own or waiting. What stays can't read a file, and the sandbox refuses its edits.
    static let codexAlone = ["shell_tool", "unified_exec", "apps", "plugins", "hooks", "multi_agent", "view_image", "image_generation",
                             "browser_use", "computer_use", "memories", "goals", "sleep_tool"].flatMap { ["-c", "features.\($0)=false"] }
        + ["-c", "agents.enabled=false", "-c", "skills.include_instructions=false", "-c", "web_search=\"disabled\""]
    static let geminiAlone = ["--skip-trust", "-e", "none", "--allowed-mcp-server-names", "none", "--admin-policy", "no-tools.toml"]
    static let geminiFiles = ["no-tools.toml": "[[rule]]\ntoolName = \"*\"\ndecision = \"deny\"\npriority = 999\n"]
    /// It starts itself a second time to get more memory; stopping the first would leave the second running.
    static let geminiEnvironment = ["GEMINI_CLI_NO_RELAUNCH": "true"]
    static let geminiHome = Home(variable: "GEMINI_CLI_HOME", folder: ".gemini",
                                 links: ["settings.json", ".env", "oauth_creds.json", "google_accounts.json", "gemini-credentials.json", "installation_id"])

    public init(_ engine: MaxEngine, _ request: MaxCLIRequest) {
        let schema = request.schema.json
        let whole = """
        \(request.instructions)

        \(request.prompt)

        Answer with one JSON object that matches this JSON Schema and nothing else, no code fence. Use no tools.
        \(schema)
        """
        switch engine {
        case .appleIntelligence, .claudeAPI, .openAIAPI, .geminiAPI, .chatGPT:
            arguments = []; input = ""; files = [:]; environment = [:]; home = nil
        case .claude:
            arguments = ["-p", "--output-format", "json"] + Self.claudeAlone
                + ["--model", request.depth == .quick ? "haiku" : "sonnet",
                   "--system-prompt", request.instructions, "--json-schema", schema]
            input = request.prompt
            files = [:]
            environment = [:]
            home = nil
        case .codex:
            arguments = ["exec", "--skip-git-repo-check", "--ephemeral", "--ignore-user-config", "--ignore-rules",
                         "--sandbox", "read-only", "--color", "never",
                         "-c", "model_reasoning_effort=\"\(request.depth == .quick ? "low" : "medium")\""]
                + Self.codexAlone + ["--output-schema", "schema.json", "-"]
            input = whole
            files = ["schema.json": schema]
            environment = [:]
            home = nil
        case .gemini:
            arguments = ["-p", "", "--output-format", "json"] + Self.geminiAlone + (request.depth == .quick ? ["-m", "flash"] : [])
            input = whole
            files = Self.geminiFiles
            environment = Self.geminiEnvironment
            home = Self.geminiHome
        }
    }
}

/// What to do after a line of a tool that is talked to while it runs.
struct MaxCLIStep: Equatable, Sendable {
    var replies: [String] = []
    var isFinished = false
}

/// Why a tool or a provider gave no answer. What they say can quote the request or the key, so only the kind is kept.
public enum MaxCLIError: String, Error, Equatable, Sendable {
    /// For an API, `notInstalled` is no key, and `signedOut` a key or sign-in that is refused.
    case notInstalled, signedOut, usageLimit, outdated, modelUnavailable, timedOut, failed
    /// Only from an API: no credit left, this account may not, too many requests just now, a conversation over the
    /// model's length, a question the model won't answer, an answer that reached its length, no network.
    case noCredit, notAllowed, busy, tooLong, declined, cutOff, offline

    /// Asking again at once would fail the same way.
    public var isLasting: Bool {
        switch self {
        case .notInstalled, .signedOut, .usageLimit, .outdated, .noCredit, .notAllowed: true
        case .modelUnavailable, .timedOut, .failed, .busy, .tooLong, .declined, .cutOff, .offline: false
        }
    }

    init(output: String) {
        let text = output.lowercased()
        func has(_ words: String...) -> Bool { words.contains(where: text.contains) }
        if has("unknown option", "unexpected argument", "unknown argument", "unrecognized", "unknown configuration field") { self = .outdated }
        else if has("usage limit", "rate limit", "hit your limit", "quota", "resource_exhausted", "credit balance") { self = .usageLimit }
        else if has("issue with the selected model", "model_not_found", "model is not supported", "modelnotfound", "requires a newer version") { self = .modelUnavailable }
        else if has("not logged in", "/login", "codex login", "api key", "unauthorized", "authentication", "auth method", "oauth") { self = .signedOut }
        else { self = .failed }
    }
}

public enum MaxCLIOutput {
    /// The answer's JSON in what the tool printed.
    public static func answer(_ engine: MaxEngine, status: Int32, output: String, errors: String) throws -> Data {
        switch engine {
        case .appleIntelligence, .claudeAPI, .openAIAPI, .geminiAPI, .chatGPT:
            throw MaxCLIError.notInstalled
        case .claude:
            guard let result = object(in: output) else { throw MaxCLIError(output: errors + output) }
            let text = result["result"] as? String ?? ""
            guard status == 0, result["is_error"] as? Bool != true else { throw MaxCLIError(output: errors + text) }
            if let structured = result["structured_output"] as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: structured) { return data }
            return try json(in: text)
        case .codex:
            guard status == 0 else { throw MaxCLIError(output: errors + output) }
            return try json(in: output)
        case .gemini:
            guard let result = object(in: output) else { throw MaxCLIError(output: errors + output) }
            if let error = result["error"] as? [String: Any] {
                throw MaxCLIError(output: (error["message"] as? String ?? "") + errors)
            }
            guard status == 0, let text = result["response"] as? String else { throw MaxCLIError(output: errors) }
            return try json(in: text)
        }
    }

    private static func json(in text: String) throws -> Data {
        guard let found = object(in: text), let data = try? JSONSerialization.data(withJSONObject: found) else { throw MaxCLIError.failed }
        return data
    }

    /// The first whole JSON object in `text`: models put a fence or a sentence round it, and tools a warning before it.
    static func object(in text: String) -> [String: Any]? {
        let bytes = Array(text.utf8)
        var start = 0
        while let open = bytes[start...].firstIndex(of: UInt8(ascii: "{")) {
            var depth = 0, quoted = false, escaped = false, end: Int?
            for i in open..<bytes.count {
                let c = bytes[i]
                if quoted {
                    if escaped { escaped = false } else if c == UInt8(ascii: "\\") { escaped = true } else if c == UInt8(ascii: "\"") { quoted = false }
                } else if c == UInt8(ascii: "\"") { quoted = true
                } else if c == UInt8(ascii: "{") { depth += 1
                } else if c == UInt8(ascii: "}") {
                    depth -= 1
                    if depth == 0 { end = i; break }
                }
            }
            if let end, let found = try? JSONSerialization.jsonObject(with: Data(bytes[open...end])) as? [String: Any] { return found }
            start = open + 1
        }
        return nil
    }
}
