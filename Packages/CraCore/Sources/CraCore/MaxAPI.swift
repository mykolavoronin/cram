import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Max and its chat straight from a provider, with the person's own API key or their ChatGPT plan (`ChatGPTSignIn`): on the
/// iPhone, which has no command-line tools, and on the Mac as a choice beside them (`MaxCLI`). A request goes to the
/// provider's own address and nowhere else. The secret is read from the Keychain for each one, sent in a header, never in
/// an address, and never in an error, a setting or a log.
public struct MaxAPI: Sendable {
    public let keys: MaxKeyStore
    let transport: MaxAPITransport
    let chatGPT: ChatGPTAccount

    public init(keys: MaxKeyStore, transport: MaxAPITransport, now: @escaping @Sendable () -> Date = { Date() }) {
        self.keys = keys
        self.transport = transport
        chatGPT = ChatGPTAccount(keys: keys, transport: transport, now: now)
    }

    /// How long a provider may stay silent: a model can think for minutes.
    static let quiet: TimeInterval = 300

    // MARK: Keys

    /// Where a person makes a key.
    public static func keyPage(_ engine: MaxEngine) -> URL? {
        switch engine {
        case .claudeAPI: URL(string: "https://platform.claude.com/settings/keys")
        case .openAIAPI: URL(string: "https://platform.openai.com/api-keys")
        case .geminiAPI: URL(string: "https://aistudio.google.com/api-keys")
        case .appleIntelligence, .claude, .codex, .gemini, .chatGPT: nil
        }
    }

    /// The key in what somebody pasted, and whose it is; nil when it is no key, so nothing else is ever sent anywhere.
    public static func key(in pasted: String) -> (engine: MaxEngine, key: String)? {
        let key = pasted.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
        guard key.utf8.count >= 20, key.utf8.count <= 512, key.utf8.allSatisfy({ $0 > 0x20 && $0 < 0x7F }) else { return nil }
        if key.hasPrefix("sk-ant-") { return (.claudeAPI, key) }
        if key.hasPrefix("sk-") { return (.openAIAPI, key) }
        if key.hasPrefix("AIza") || key.hasPrefix("AQ.") { return (.geminiAPI, key) }
        return nil
    }

    /// Asks the provider for its models with a new key. An answer means the key is good; then save it (`keys.save`).
    public func check(_ key: String, for engine: MaxEngine) async throws -> [MaxModel] {
        try await models(engine, secret: key)
    }

    // MARK: Asking

    /// The models this key or plan can use, the newest first.
    public func models(_ engine: MaxEngine) async throws -> [MaxModel] {
        try await models(engine, secret: secret(engine))
    }

    /// The answer to the newest of `messages`, as it is written. Ending the loop over it, or cancelling its task, stops it.
    /// It throws a `MaxCLIError`; what came before stays good. `models`: the last list, for the default one.
    /// `maximumTokens` limits the answer with the model's thinking; a ChatGPT plan takes no limit. `apps`: the connected apps it
    /// may read; their instructions then stand in for `instructions`.
    public func chat(_ messages: [MaxChat.Message], pages: [MaxChat.Page] = [], engine: MaxEngine, choice: MaxModelChoice = .init(),
                     models: [MaxModel] = [], instructions: String? = nil, maximumTokens: Int? = nil,
                     apps: MaxChat.Apps? = nil, pictures: [MaxChat.Picture] = []) -> AsyncThrowingStream<MaxChat.Event, Error> {
        MaxChat.answer(messages, pages: pages, apps: apps, instructions: instructions, pictures: pictures) { prompt, instructions, round in
            let secret = try await secret(engine)
            let model = try await model(engine, .thorough, choice: choice, models: models, secret: secret)
            let question = Question(engine: engine, model: model, effort: choice.effort, instructions: instructions, prompt: prompt, pictures: pictures, maximumTokens: maximumTokens)
            try await run(question, secret: secret, timeout: Self.quiet, round.take)
            round.end()
        }
    }

    /// One answer in the shape of `schema`.
    public func ask<Answer: Decodable>(_ type: Answer.Type, engine: MaxEngine, instructions: String, prompt: String, schema: MaxSchema,
                                       depth: MaxCLIRequest.Depth = .quick, models: [MaxModel] = [], timeout: TimeInterval = 75) async throws -> Answer {
        let data = try await answer(.init(instructions: instructions, prompt: prompt, schema: schema, depth: depth), engine: engine, models: models, timeout: timeout)
        guard let answer = try? JSONDecoder().decode(type, from: data) else { throw MaxCLIError.failed }
        return answer
    }

    func answer(_ request: MaxCLIRequest, engine: MaxEngine, models: [MaxModel], timeout: TimeInterval) async throws -> Data {
        do {
            let secret = try await secret(engine)
            let model = try await model(engine, request.depth, choice: .init(), models: models, secret: secret)
            let efforts = models.first { $0.id == model }?.efforts ?? []
            let question = Question(engine: engine, model: model, effort: request.depth == .quick && efforts.contains("low") ? "low" : nil,
                                    instructions: request.instructions, prompt: request.prompt, schema: request.schema, maximumTokens: 16_000)
            return try await withThrowingTaskGroup(of: String.self) { group in
                group.addTask {
                    var text = ""
                    try await run(question, secret: secret, timeout: timeout) { if case .text(let piece) = $0 { text += piece } }
                    return text
                }
                group.addTask {
                    try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    throw MaxCLIError.timedOut
                }
                defer { group.cancelAll() }
                guard let text = try await group.next(), let found = MaxCLIOutput.object(in: text) else { throw MaxCLIError.failed }
                return try JSONSerialization.data(withJSONObject: found)
            }
        } catch {
            throw Self.kind(error)
        }
    }

    private func secret(_ engine: MaxEngine) async throws -> String {
        guard engine.isAPI else { throw MaxCLIError.notInstalled }
        if engine == .chatGPT { return try await chatGPT.token() }
        guard let key = try keys.read(engine) else { throw MaxCLIError.notInstalled }
        return key
    }

    private func models(_ engine: MaxEngine, secret: String) async throws -> [MaxModel] {
        guard let request = Self.modelsRequest(engine, secret: secret) else { throw MaxCLIError.notInstalled }
        do {
            let (status, data) = try await transport.data(for: request)
            guard status == 200 else { throw MaxCLIError(engine, status: status, body: data) }
            guard let models = MaxModel.list(engine, api: data) else { throw MaxCLIError.failed }
            return models
        } catch {
            throw Self.kind(error)
        }
    }

    private func model(_ engine: MaxEngine, _ depth: MaxCLIRequest.Depth, choice: MaxModelChoice, models list: [MaxModel], secret: String) async throws -> String {
        if let model = choice.model { return model }
        if let model = MaxModel.preferred(engine, depth, in: list) { return model }
        guard let model = MaxModel.preferred(engine, depth, in: try await models(engine, secret: secret)) else { throw MaxCLIError.modelUnavailable }
        return model
    }

    /// Asks, and hands on what comes back. It returns when the answer is whole.
    private func run(_ question: Question, secret: String, timeout: TimeInterval, _ event: (MaxChat.Event) -> Void) async throws {
        let (status, lines) = try await transport.lines(for: question.request(secret: secret, timeout: timeout))
        guard status == 200 else {
            var body = ""
            for try await line in lines where body.utf8.count < 65_536 { body += line + "\n" }
            throw MaxCLIError(question.engine, status: status, body: Data(body.utf8))
        }
        var reader = MaxAPIReader(question.engine)
        for try await line in lines {
            let read = try reader.read(line)
            read.events.forEach(event)
            if let ending = reader.ending { throw ending }
            if read.step.isFinished { return }
        }
        try Task.checkCancellation()
        throw MaxCLIError.failed
    }

    /// Only the kind of a failure goes on: a network error holds the request's address.
    static func kind(_ error: Error) -> Error {
        if error is CancellationError || error is MaxCLIError { return error }
        switch (error as? URLError)?.code {
        case nil: return MaxCLIError.failed
        case .cancelled?: return CancellationError()
        case .timedOut?: return MaxCLIError.timedOut
        case .notConnectedToInternet?, .networkConnectionLost?, .cannotFindHost?, .cannotConnectToHost?, .dnsLookupFailed?, .dataNotAllowed?, .internationalRoamingOff?:
            return MaxCLIError.offline
        default: return MaxCLIError.failed
        }
    }
}

/// The way to the network, so tests need none.
public protocol MaxAPITransport: Sendable {
    /// The answer line by line as it arrives.
    func lines(for request: URLRequest) async throws -> (status: Int, lines: AsyncThrowingStream<String, Error>)
}

extension MaxAPITransport {
    /// A whole answer.
    func data(for request: URLRequest) async throws -> (status: Int, body: Data) {
        let (status, lines) = try await lines(for: request)
        var body = Data()
        for try await line in lines {
            guard body.count < 8_000_000 else { throw MaxCLIError.failed }
            body += Data((line + "\n").utf8)
        }
        try Task.checkCancellation()
        return (status, body)
    }
}

// MARK: - Requests

extension MaxAPI {
    struct Question: Equatable, Sendable {
        var engine: MaxEngine
        var model: String
        var effort: String?
        var instructions: String
        var prompt: String
        var pictures: [MaxChat.Picture] = []
        var schema: MaxSchema?
        var maximumTokens: Int?

        func request(secret: String, timeout: TimeInterval) -> URLRequest {
            var request = MaxAPI.request(engine, secret: secret, path: path, timeout: timeout)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
            if engine == .claudeAPI, hasFallbacks { request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta") }
            return request
        }

        private var path: String {
            switch engine {
            case .claudeAPI: return "messages"
            case .geminiAPI:
                let id = model.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._"))) ?? model
                return "models/\(id):streamGenerateContent?alt=sse"
            default: return "responses"
            }
        }

        /// These Claude models may leave a harmless question to another one when their safety check stops it; the others refuse the setting.
        private var hasFallbacks: Bool {
            ["claude-fable-5-1", "claude-fable-5-2", "claude-opus-5", "claude-sonnet-5-5", "claude-sonnet-5-6"].contains(where: model.hasPrefix)
        }

        private var body: Data {
            // The schema goes in as text: a dictionary would lose its fields' order.
            let mark = "schema-\(UUID().uuidString)"
            var body: [String: Any]
            switch engine {
            case .claudeAPI:
                body = ["model": model, "max_tokens": maximumTokens ?? 64_000, "stream": true, "system": instructions,
                        "messages": [["role": "user", "content": pictures.isEmpty ? prompt as Any : MaxChat.claudeContent(prompt, pictures)]]]
                var output: [String: Any] = [:]
                output["effort"] = effort
                if schema != nil { output["format"] = ["type": "json_schema", "schema": mark] }
                if !output.isEmpty { body["output_config"] = output }
                if hasFallbacks { body["fallbacks"] = "default" }
            case .geminiAPI:
                body = ["system_instruction": ["parts": [["text": instructions]]], "contents": [["role": "user", "parts": pictures.map { ["inline_data": ["mime_type": $0.type, "data": $0.data.base64EncodedString()]] } + [["text": prompt]]]]]
                var configuration: [String: Any] = [:]
                configuration["maxOutputTokens"] = maximumTokens
                if let effort { configuration["thinkingConfig"] = ["thinkingLevel": effort] }
                if schema != nil {
                    configuration["responseMimeType"] = "application/json"
                    configuration["responseJsonSchema"] = mark
                }
                if !configuration.isEmpty { body["generationConfig"] = configuration }
            default:
                // OpenAI keeps nothing of it (`store`).
                let content = [["type": "input_text", "text": prompt]] + pictures.map { ["type": "input_image", "image_url": $0.address] }
                body = ["model": model, "instructions": instructions, "input": [["role": "user", "content": pictures.isEmpty ? prompt as Any : content]], "store": false, "stream": true]
                if let effort { body["reasoning"] = ["effort": effort] }
                if schema != nil { body["text"] = ["format": ["type": "json_schema", "name": "answer", "strict": true, "schema": mark] as [String: Any]] }
                if engine != .chatGPT, let maximumTokens { body["max_output_tokens"] = maximumTokens }
            }
            guard let data = try? JSONSerialization.data(withJSONObject: body, options: .sortedKeys) else { return Data() }
            guard let schema else { return data }
            return Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"\(mark)\"", with: schema.json).utf8)
        }
    }

    static func modelsRequest(_ engine: MaxEngine, secret: String) -> URLRequest? {
        switch engine {
        case .appleIntelligence, .claude, .codex, .gemini: nil
        case .claudeAPI: request(engine, secret: secret, path: "models?limit=1000", timeout: 30)
        case .geminiAPI: request(engine, secret: secret, path: "models?pageSize=1000", timeout: 30)
        case .openAIAPI, .chatGPT: request(engine, secret: secret, path: "models", timeout: 30)
        }
    }

    private static func request(_ engine: MaxEngine, secret: String, path: String, timeout: TimeInterval) -> URLRequest {
        let base: String, header: (String, String)
        switch engine {
        case .claudeAPI: base = "https://api.anthropic.com/v1/"; header = ("x-api-key", secret)
        case .geminiAPI: base = "https://generativelanguage.googleapis.com/v1beta/"; header = ("x-goog-api-key", secret)
        default: base = "https://api.openai.com/v1/"; header = ("Authorization", "Bearer \(secret)")
        }
        var request = URLRequest(url: URL(string: base + path)!, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        request.setValue(header.1, forHTTPHeaderField: header.0)
        if engine == .claudeAPI { request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version") }
        return request
    }
}

// MARK: - Answers

/// Reads a provider's stream, line by line. Each event is one `data:` line.
struct MaxAPIReader: Sendable {
    let engine: MaxEngine
    /// Why the answer ended early, when the same line still held some of it.
    private(set) var ending: MaxCLIError?
    private var item: String?
    private var wroteText = false

    init(_ engine: MaxEngine) { self.engine = engine }

    mutating func read(_ line: String) throws -> MaxChatReader.Read {
        guard line.hasPrefix("data:"), let event = (try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8))) as? [String: Any] else { return .init() }
        switch engine {
        case .claudeAPI: return try claude(event)
        case .geminiAPI: return try gemini(event)
        default: return try openAI(event)
        }
    }

    /// A provider can write several texts; they are paragraphs of one answer.
    private mutating func text(_ text: String, item new: String?) -> [MaxChat.Event] {
        guard !text.isEmpty else { return [] }
        let gap = wroteText && new != item
        item = new
        wroteText = true
        return [.text(gap ? "\n\n" + text : text)]
    }

    private func finished(_ events: [MaxChat.Event] = []) throws -> MaxChatReader.Read {
        guard wroteText else { throw MaxCLIError.failed }
        return .init(events: events, step: .init(isFinished: true))
    }

    private mutating func claude(_ event: [String: Any]) throws -> MaxChatReader.Read {
        switch event["type"] as? String {
        case "content_block_start":
            return .init(events: (event["content_block"] as? [String: Any])?["type"] as? String == "thinking" ? [.thinking] : [])
        case "content_block_delta":
            guard let delta = event["delta"] as? [String: Any], delta["type"] as? String == "text_delta" else { return .init() }
            return .init(events: text(delta["text"] as? String ?? "", item: (event["index"] as? Int).map(String.init)))
        case "message_delta":
            switch (event["delta"] as? [String: Any])?["stop_reason"] as? String {
            case "refusal": throw MaxCLIError.declined
            case "max_tokens": throw MaxCLIError.cutOff
            case "model_context_window_exceeded": throw MaxCLIError.tooLong
            case "schema_enforcement_failed": throw MaxCLIError.failed
            default: return .init()
            }
        case "message_stop":
            return try finished()
        case "error":
            throw MaxCLIError(engine, status: 0, error: event["error"] as? [String: Any] ?? [:])
        default:
            return .init()
        }
    }

    private mutating func openAI(_ event: [String: Any]) throws -> MaxChatReader.Read {
        let response = event["response"] as? [String: Any] ?? [:]
        switch event["type"] as? String {
        case "response.output_item.added":
            return .init(events: (event["item"] as? [String: Any])?["type"] as? String == "reasoning" ? [.thinking] : [])
        case "response.output_text.delta":
            return .init(events: text(event["delta"] as? String ?? "", item: event["item_id"] as? String))
        case "response.refusal.delta", "response.refusal.done":
            throw MaxCLIError.declined
        case "response.completed":
            return try finished()
        case "response.incomplete":
            throw (response["incomplete_details"] as? [String: Any])?["reason"] as? String == "content_filter" ? MaxCLIError.declined : .cutOff
        case "response.failed":
            throw MaxCLIError(engine, status: 0, error: response["error"] as? [String: Any] ?? [:])
        case "error":
            throw MaxCLIError(engine, status: 0, error: event["error"] as? [String: Any] ?? event)
        default:
            return .init()
        }
    }

    private mutating func gemini(_ event: [String: Any]) throws -> MaxChatReader.Read {
        if let error = event["error"] as? [String: Any] { throw MaxCLIError(engine, status: error["code"] as? Int ?? 0, error: error) }
        if (event["promptFeedback"] as? [String: Any])?["blockReason"] != nil { throw MaxCLIError.declined }
        guard let candidate = (event["candidates"] as? [[String: Any]])?.first else { return .init() }
        var events: [MaxChat.Event] = []
        for part in (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? [] {
            events += part["thought"] as? Bool == true ? [.thinking] : text(part["text"] as? String ?? "", item: nil)
        }
        switch candidate["finishReason"] as? String {
        case nil: return .init(events: events)
        case "STOP": return try finished(events)
        case let reason:
            switch reason {
            case "MAX_TOKENS", "CONTINUATION": ending = .cutOff
            case "SAFETY", "RECITATION", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII", "LANGUAGE", "ESCALATION": ending = .declined
            case "PUP_LIMITED_DISABLED": ending = .notAllowed
            default: ending = .failed
            }
            return .init(events: events)
        }
    }
}

extension MaxCLIError {
    /// A provider's refusal. OpenAI's text quotes part of a wrong key, so none of it is kept.
    init(_ engine: MaxEngine, status: Int, body: Data) {
        let found = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        self.init(engine, status: status, error: found?["error"] as? [String: Any] ?? [:])
    }

    init(_ engine: MaxEngine, status: Int, error: [String: Any]) {
        let details = (error["details"] as? [[String: Any]])?.compactMap { $0["reason"] as? String }
            ?? [(error["details"] as? [String: Any])?["error_code"] as? String].compactMap { $0 }
        let codes = Set(["code", "type", "status"].compactMap { error[$0] as? String } + details)
        let message = (error["message"] as? String ?? "").lowercased()
        func has(_ names: String...) -> Bool { !codes.isDisjoint(with: names) }

        if has("invalid_api_key", "authentication_error", "API_KEY_INVALID", "UNAUTHENTICATED", "subscription_sharing_invalid_user") { self = .signedOut }
        else if has("insufficient_quota", "billing_error", "enforced_spend_limit_reached", "billing_hard_limit_reached") || message.contains("credit balance") { self = .noCredit }
        else if has("subscription_sharing_usage_limit_exceeded") { self = .usageLimit }
        else if has("model_not_found", "not_found_error", "NOT_FOUND") { self = .modelUnavailable }
        else if has("context_length_exceeded", "request_too_large") || message.contains("prompt is too long") || message.contains("token count exceeds")
                    || message.contains("exceeds the maximum number of tokens") { self = .tooLong }
        else if has("rate_limit_error", "rate_limit_exceeded", "overloaded_error", "RESOURCE_EXHAUSTED", "UNAVAILABLE", "server_is_overloaded",
                    "subscription_sharing_usage_unavailable", "subscription_sharing_user_unavailable") { self = .busy }
        else if has("content_policy_violation", "invalid_prompt") { self = .declined }
        // Google says so when it isn't offered in the country without a paid account.
        else if has("FAILED_PRECONDITION") { self = .notAllowed }
        else {
            switch status {
            case 401: self = .signedOut
            case 402: self = .noCredit
            // Google blocks a key that leaked, or that isn't for this API, with the same status.
            case 403: self = engine == .geminiAPI ? .signedOut : .notAllowed
            case 404: self = .modelUnavailable
            case 408, 504: self = .timedOut
            case 413: self = .tooLong
            case 429, 503, 529: self = .busy
            default: self = .failed
            }
        }
    }
}

// MARK: - Models

extension MaxModel {
    /// Cra's pick while the person has made none: the provider's everyday model for a chat, its small one for a name or a
    /// title. The next one of the family takes over when the provider drops it. Nil for a ChatGPT plan, whose own list says.
    static func preferred(_ engine: MaxEngine, _ depth: MaxCLIRequest.Depth, in models: [MaxModel]) -> String? {
        let known: (id: String, family: String)
        switch (engine, depth) {
        case (.claudeAPI, .thorough): known = ("claude-opus-5-6", "opus")
        case (.claudeAPI, .quick): known = ("claude-haiku-5-5", "haiku")
        case (.openAIAPI, .thorough), (.chatGPT, .thorough): known = ("gpt-6.2-sol", "sol")
        case (.openAIAPI, .quick), (.chatGPT, .quick): known = ("gpt-6-luna", "luna")
        case (.geminiAPI, .thorough): known = ("gemini-4-neon", "neon")
        case (.geminiAPI, .quick): known = ("gemini-helium", "helium")
        default: return nil
        }
        if models.isEmpty { return engine == .chatGPT ? nil : known.id }
        // The provider puts a plan's own first.
        if engine == .chatGPT, depth == .thorough { return models[0].id }
        let current = models.filter { !$0.isOlder }
        return (models.first { $0.id == known.id } ?? current.first { $0.id.split(separator: "-").contains(Substring(known.family)) } ?? current.first ?? models.first)?.id
    }

    /// The chat models in a provider's list, nil when it can't be read. The lists also hold models for sound, pictures and
    /// search, dated copies and versions years old: those are left out, or marked older.
    static func list(_ engine: MaxEngine, api data: Data) -> [MaxModel]? {
        guard let found = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let rows = (found["data"] ?? found["models"]) as? [[String: Any]] ?? []
        var models: [MaxModel]
        switch engine {
        case .appleIntelligence, .claude, .codex, .gemini: return nil
        case .claudeAPI:
            models = rows.compactMap { row in
                guard let id = row["id"] as? String else { return nil }
                let effort = (row["capabilities"] as? [String: Any])?["effort"] as? [String: Any] ?? [:]
                let efforts = ["low", "medium", "high", "xhigh", "max"].filter { (effort[$0] as? [String: Any])?["supported"] as? Bool == true }
                return MaxModel(id: id, title: row["display_name"] as? String ?? id, efforts: efforts)
            }
        case .openAIAPI:
            let other = ["audio", "image", "live", "realtime", "transcribe", "tts", "search", "instruct", "cyber", "codex", "oss", "chat", "preview"]
            models = rows.compactMap { row in
                guard let id = row["id"] as? String, id.hasPrefix("gpt-") else { return nil }
                let words = id.split(separator: "-").map(String.init)
                // A dated copy ends in the year, month and day.
                guard words.count > 1, let version = Double(words[1]), version >= 5, !words.contains(where: other.contains),
                      !words.dropFirst(2).contains(where: { Int($0) != nil }) else { return nil }
                let title = (["GPT-\(words[1])"] + words.dropFirst(2).map { $0.prefix(1).uppercased() + $0.dropFirst() }).joined(separator: " ")
                return MaxModel(id: id, title: title, efforts: words.contains("pro") ? [] : ["low", "medium", "high"])
            }
        case .geminiAPI:
            let other = ["audio", "image", "live", "tts", "embedding", "robotics", "computer", "omni", "nano", "preview", "exp", "latest", "customtools"]
            models = rows.compactMap { row in
                guard let name = row["name"] as? String, (row["supportedGenerationMethods"] as? [String])?.contains("generateContent") == true else { return nil }
                let id = name.hasPrefix("models/") ? String(name.dropFirst(7)) : name
                let words = id.split(separator: "-").map(String.init)
                guard words.first == "gemini", !words.contains(where: other.contains), words.last.map({ $0.count == 3 && Int($0) != nil }) != true else { return nil }
                // Before 3 a model takes a number of tokens to think with, not a level.
                let levels = row["thinking"] as? Bool == true && (version(id) ?? [9])[0] >= 3
                return MaxModel(id: id, title: row["displayName"] as? String ?? id, detail: row["description"] as? String ?? "", efforts: levels ? ["low", "medium", "high"] : [])
            }
        case .chatGPT:
            models = rows.compactMap { row in
                guard let id = row["slug"] as? String, row["visibility"] as? String == "list" else { return nil }
                return MaxModel(id: id, title: row["display_name"] as? String ?? id)
            }
        }
        if engine != .chatGPT { models = newestFirst(models) }
        guard !models.isEmpty else { return nil }
        let pick = preferred(engine, .thorough, in: models)
        return models.map { MaxModel(id: $0.id, title: $0.title, detail: $0.detail, efforts: $0.efforts, isDefault: $0.id == pick, isOlder: $0.isOlder) }
    }

    /// The newest version of each family that is still on the newest first number, then the rest.
    private static func newestFirst(_ models: [MaxModel]) -> [MaxModel] {
        func family(_ id: String) -> String { id.split(separator: "-").filter { Double($0) == nil }.joined(separator: "-") }
        var newest: [String: [Int]] = [:]
        for model in models {
            guard let version = version(model.id) else { continue }
            if newest[family(model.id)].map({ $0.lexicographicallyPrecedes(version) }) ?? true { newest[family(model.id)] = version }
        }
        let first = newest.values.compactMap(\.first).max() ?? 0
        let marked = models.map { model -> MaxModel in
            let version = version(model.id)
            let isOlder = version.map { $0[0] < first || $0 != newest[family(model.id)] } ?? false
            return MaxModel(id: model.id, title: model.title, detail: model.detail, efforts: model.efforts, isOlder: isOlder)
        }
        return marked.filter { !$0.isOlder } + marked.filter(\.isOlder)
    }

    /// 5 and 6 in "claude-opus-5-6", 6 and 2 in "gpt-6.2-sol". A date is no version.
    private static func version(_ id: String) -> [Int]? {
        let numbers = id.split(separator: "-").filter { $0.count < 6 && Double($0) != nil }.flatMap { $0.split(separator: ".").compactMap { Int($0) } }
        return numbers.isEmpty ? nil : numbers
    }
}
