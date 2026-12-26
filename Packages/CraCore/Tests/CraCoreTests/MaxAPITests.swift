import Foundation
import Testing
@testable import CraCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Answers from a list instead of the network, and keeps what was asked.
private final class Provider: MaxAPITransport, @unchecked Sendable {
    struct Answer { var status = 200; var text = ""; var hangs = false; var error: Error? }
    private let lock = NSLock()
    private var answers: [Answer]
    private var seen: [URLRequest] = []
    private(set) var stopped = false

    init(_ answers: Answer...) { self.answers = answers }
    var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return seen }
    private func next(_ request: URLRequest) -> Answer {
        lock.lock(); defer { lock.unlock() }
        seen.append(request)
        return answers.isEmpty ? Answer(status: 500) : answers.removeFirst()
    }

    func lines(for request: URLRequest) async throws -> (status: Int, lines: AsyncThrowingStream<String, Error>) {
        let answer = next(request)
        if answer.text.isEmpty, let error = answer.error { throw error }
        return (answer.status, AsyncThrowingStream { continuation in
            continuation.onTermination = { _ in self.stopped = true }
            answer.text.split(separator: "\n").forEach { continuation.yield(String($0)) }
            if !answer.hangs { continuation.finish(throwing: answer.error) }
        })
    }
}

private func json(_ request: URLRequest?) -> [String: Any] {
    (request?.httpBody).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
}

private func collect(_ stream: AsyncThrowingStream<MaxChat.Event, Error>) async -> (events: [MaxChat.Event], error: MaxCLIError?) {
    var events: [MaxChat.Event] = []
    do { for try await event in stream { events.append(event) } } catch { return (events, error as? MaxCLIError) }
    return (events, nil)
}

private let claudeAnswer = """
event: message_start
data: {"type":"message_start","message":{"id":"m"}}
data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}
data: {"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}
data: {"type":"ping"}
data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Pa"}}
data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"ris"}}
data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}
data: {"type":"message_stop"}
"""
private let openAIAnswer = """
data: {"type":"response.created","response":{}}
data: {"type":"response.output_item.added","item":{"type":"reasoning"}}
data: {"type":"response.output_text.delta","item_id":"a","delta":"Pa"}
data: {"type":"response.output_text.delta","item_id":"a","delta":"ris"}
data: {"type":"response.completed","response":{}}
"""
private let geminiAnswer = """
data: {"candidates":[{"content":{"role":"model","parts":[{"text":"Hm","thought":true}]}}]}
data: {"candidates":[{"content":{"role":"model","parts":[{"text":"Pa"}]}}]}
data: {"candidates":[{"content":{"role":"model","parts":[{"text":"ris"}]},"finishReason":"STOP"}]}
"""
private let question = [MaxChat.Message(.person, "What is the capital of France?")]
private let keys = MaxKeysInMemory([.claudeAPI: "sk-ant-secret", .openAIAPI: "sk-secret", .geminiAPI: "AQ.secret"])

@Suite struct MaxAPITests {
    @Test(arguments: [(MaxEngine.claudeAPI, claudeAnswer), (.openAIAPI, openAIAnswer), (.geminiAPI, geminiAnswer)])
    func anAnswerArrivesInPieces(_ engine: MaxEngine, _ answer: String) async {
        let provider = Provider(.init(text: answer))
        let got = await collect(MaxAPI(keys: keys, transport: provider).chat(question, engine: engine))
        #expect(got.events == [.thinking, .text("Pa"), .text("ris")])
        #expect(got.error == nil)
        #expect(provider.requests.count == 1)
    }

    @Test func claudeIsAskedItsWay() async {
        let provider = Provider(.init(text: claudeAnswer), .init(text: claudeAnswer))
        let api = MaxAPI(keys: keys, transport: provider)
        _ = await collect(api.chat(question, pages: [.init(title: "T", url: "https://example.org", text: "Page words")], engine: .claudeAPI,
                                   choice: .init(effort: "high")))
        let request = provider.requests.first
        #expect(request?.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request?.value(forHTTPHeaderField: "x-api-key") == "sk-ant-secret")
        #expect(request?.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request?.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")
        let body = json(request)
        #expect(body["model"] as? String == "claude-opus-5-6")
        #expect(body["fallbacks"] as? String == "default")
        #expect((body["output_config"] as? [String: Any])?["effort"] as? String == "high")
        #expect(body["system"] as? String == MaxChat.instructions)
        let sent = (body["messages"] as? [[String: Any]])?.first?["content"] as? String ?? ""
        #expect(sent.contains("Page words") && sent.hasSuffix("What is the capital of France?"))
        // Haiku refuses the fallback setting.
        _ = await collect(api.chat(question, engine: .claudeAPI, choice: .init(model: "claude-haiku-5-5"), maximumTokens: 500))
        #expect(json(provider.requests.last)["fallbacks"] == nil)
        #expect(json(provider.requests.last)["output_config"] == nil)
        #expect(json(provider.requests.last)["max_tokens"] as? Int == 500)
        #expect(provider.requests.last?.value(forHTTPHeaderField: "anthropic-beta") == nil)
    }

    @Test func openAIKeepsNothing() async {
        let provider = Provider(.init(text: openAIAnswer))
        _ = await collect(MaxAPI(keys: keys, transport: provider).chat(question, engine: .openAIAPI, choice: .init(model: "gpt-6-luna", effort: "low"), maximumTokens: 900))
        let request = provider.requests.first, body = json(request)
        #expect(request?.url?.absoluteString == "https://api.openai.com/v1/responses")
        #expect(request?.value(forHTTPHeaderField: "Authorization") == "Bearer sk-secret")
        #expect(body["store"] as? Bool == false)
        #expect(body["model"] as? String == "gpt-6-luna")
        #expect((body["reasoning"] as? [String: Any])?["effort"] as? String == "low")
        #expect(body["max_output_tokens"] as? Int == 900)
    }

    @Test func geminiGetsItsKeyInAHeader() async {
        let provider = Provider(.init(text: geminiAnswer))
        _ = await collect(MaxAPI(keys: keys, transport: provider).chat(question, engine: .geminiAPI, choice: .init(effort: "low")))
        let request = provider.requests.first
        #expect(request?.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-4-neon:streamGenerateContent?alt=sse")
        #expect(request?.value(forHTTPHeaderField: "x-goog-api-key") == "AQ.secret")
        let thinking = (json(request)["generationConfig"] as? [String: Any])?["thinkingConfig"] as? [String: Any]
        #expect(thinking?["thinkingLevel"] as? String == "low")
    }

    private struct Name: Decodable { let topic: String; let name: String }

    @Test func aShapedAnswerKeepsItsFieldsInOrder() async throws {
        let schema = MaxSchema.object([.init("topic", .string("First")), .init("name", .string("Then \"this\""))])
        let texts: [(MaxEngine, String)] = [
            (.claudeAPI, #"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"{\"topic\":\"t\",\"name\":\"n\"}"}}"# + "\ndata: {\"type\":\"message_stop\"}"),
            (.openAIAPI, #"data: {"type":"response.output_text.delta","item_id":"a","delta":"{\"topic\":\"t\",\"name\":\"n\"}"}"# + "\ndata: {\"type\":\"response.completed\"}"),
            (.geminiAPI, #"data: {"candidates":[{"content":{"parts":[{"text":"{\"topic\":\"t\",\"name\":\"n\"}"}]},"finishReason":"STOP"}]}"#),
        ]
        for (engine, text) in texts {
            let provider = Provider(.init(text: text))
            let name = try await MaxAPI(keys: keys, transport: provider).ask(Name.self, engine: engine, instructions: "Name it", prompt: "Tabs", schema: schema)
            #expect(name.name == "n")
            let body = String(decoding: provider.requests.first?.httpBody ?? Data(), as: UTF8.self)
            #expect(body.contains(schema.json))
            #expect(!json(provider.requests.first).isEmpty)
        }
    }

    @Test func aSmallModelMakesTheNames() async throws {
        let provider = Provider(.init(text: claudeAnswer))
        _ = try? await MaxAPI(keys: keys, transport: provider).ask(Name.self, engine: .claudeAPI, instructions: "i", prompt: "p", schema: .object([]))
        #expect(json(provider.requests.first)["model"] as? String == "claude-haiku-5-5")
    }

    // As the providers answered on 2026-12-25 to made-up keys; the others from their documentation.
    @Test(arguments: [
        (MaxEngine.claudeAPI, 401, #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"},"request_id":"r"}"#, MaxCLIError.signedOut),
        (.openAIAPI, 401, #"{"error":{"message":"Incorrect API key provided: sk-x.","type":"invalid_request_error","code":"invalid_api_key","param":null},"status":401}"#, .signedOut),
        (.geminiAPI, 400, #"{"error":{"code":400,"message":"API key not valid.","status":"INVALID_ARGUMENT","details":[{"reason":"API_KEY_INVALID"}]}}"#, .signedOut),
        (.geminiAPI, 401, #"{"error":{"code":401,"message":"API key not valid.","status":"UNAUTHENTICATED","details":[{"reason":"ACCESS_TOKEN_TYPE_UNSUPPORTED"}]}}"#, .signedOut),
        (.claudeAPI, 400, #"{"error":{"type":"invalid_request_error","message":"prompt is too long: 1200000 tokens"}}"#, .tooLong),
        (.claudeAPI, 400, #"{"error":{"type":"invalid_request_error","message":"Your credit balance is too low"}}"#, .noCredit),
        (.claudeAPI, 429, #"{"error":{"type":"rate_limit_error","message":"m","details":{"error_code":"enforced_spend_limit_reached"}}}"#, .noCredit),
        (.claudeAPI, 429, #"{"error":{"type":"rate_limit_error","message":"m"}}"#, .busy),
        (.claudeAPI, 529, #"{"error":{"type":"overloaded_error","message":"m"}}"#, .busy),
        (.claudeAPI, 404, #"{"error":{"type":"not_found_error","message":"model: x"}}"#, .modelUnavailable),
        (.openAIAPI, 429, #"{"error":{"message":"m","type":"insufficient_quota","code":"insufficient_quota"}}"#, .noCredit),
        (.openAIAPI, 400, #"{"error":{"message":"m","type":"invalid_request_error","code":"context_length_exceeded"}}"#, .tooLong),
        (.chatGPT, 429, #"{"error":{"message":"m","code":"subscription_sharing_usage_limit_exceeded"}}"#, .usageLimit),
        (.chatGPT, 403, #"{"error":{"message":"m","code":"subscription_sharing_user_not_eligible"}}"#, .notAllowed),
        (.chatGPT, 503, #"{"detail":"m"}"#, .busy),
        (.openAIAPI, 500, "<html>", .failed),
    ])
    func aRefusalHasItsReason(_ engine: MaxEngine, _ status: Int, _ body: String, _ expected: MaxCLIError) async {
        let store = MaxKeysInMemory([engine: engine == .chatGPT ? ChatGPTSignInTests.saved() : "key"])
        let got = await collect(MaxAPI(keys: store, transport: Provider(.init(status: status, text: body)), now: { ChatGPTSignInTests.now })
            .chat(question, engine: engine, choice: .init(model: "m")))
        #expect(got.error == expected)
        #expect(got.events.isEmpty)
    }

    @Test(arguments: [
        (MaxEngine.claudeAPI, #"data: {"type":"message_delta","delta":{"stop_reason":"refusal"}}"#, MaxCLIError.declined),
        (.claudeAPI, #"data: {"type":"message_delta","delta":{"stop_reason":"max_tokens"}}"#, .cutOff),
        (.claudeAPI, #"data: {"type":"error","error":{"type":"overloaded_error"}}"#, .busy),
        (.openAIAPI, #"data: {"type":"response.incomplete","response":{"incomplete_details":{"reason":"max_output_tokens"}}}"#, .cutOff),
        (.openAIAPI, #"data: {"type":"response.failed","response":{"error":{"code":"subscription_sharing_usage_limit_exceeded"}}}"#, .usageLimit),
        (.geminiAPI, #"data: {"candidates":[{"content":{"parts":[{"text":""}]},"finishReason":"SAFETY"}]}"#, .declined),
        (.geminiAPI, #"data: {"promptFeedback":{"blockReason":"SAFETY"}}"#, .declined),
        // Over without its last line.
        (.claudeAPI, "data: {\"type\":\"ping\"}", .failed),
    ])
    func anAnswerThatStopsSaysWhy(_ engine: MaxEngine, _ line: String, _ expected: MaxCLIError) async {
        let first = ["claudeAPI": claudeAnswer, "openAIAPI": openAIAnswer, "geminiAPI": geminiAnswer][engine.rawValue]!
            .split(separator: "\n").filter { $0.contains("Pa") }.joined()
        let got = await collect(MaxAPI(keys: keys, transport: Provider(.init(text: first + "\n" + line))).chat(question, engine: engine))
        #expect(got.events == [.text("Pa")])
        #expect(got.error == expected)
    }

    @Test func geminisLastPieceStaysWhenItIsCutOff() async {
        let line = #"data: {"candidates":[{"content":{"parts":[{"text":"Par"}]},"finishReason":"MAX_TOKENS"}]}"#
        let got = await collect(MaxAPI(keys: keys, transport: Provider(.init(text: line))).chat(question, engine: .geminiAPI))
        #expect(got.events == [.text("Par")])
        #expect(got.error == .cutOff)
    }

    @Test func noNetworkSaysSo() async {
        for (code, expected) in [(URLError.Code.notConnectedToInternet, MaxCLIError.offline), (.timedOut, .timedOut), (.badServerResponse, .failed)] {
            let got = await collect(MaxAPI(keys: keys, transport: Provider(.init(error: URLError(code)))).chat(question, engine: .openAIAPI))
            #expect(got.error == expected)
        }
    }

    /// A provider reads the connected apps as the tools do: it asks, Cram reads, and it is asked again.
    @Test func aProviderReadsConnectedApps() async throws {
        let ask = #"data: {"type":"response.output_text.delta","item_id":"a","delta":"{\"read\":\"gmail\",\"search\":\"invoice\"}"}"# + "\ndata: {\"type\":\"response.completed\"}"
        let provider = Provider(.init(text: ask), .init(text: openAIAnswer))
        let gmail = try #require(ConnectedApp.all.first { $0.id == .gmail })
        let apps = MaxChat.Apps([gmail], now: Date(timeIntervalSince1970: 0), calendar: Calendar(identifier: .gregorian)) { _ in .text("Invoice from Ada") }
        let got = await collect(MaxAPI(keys: keys, transport: provider).chat(question, engine: .openAIAPI, apps: apps))
        #expect(got.events == [.reading(.gmail), .read(.gmail), .thinking, .text("Pa"), .text("ris")])
        #expect(got.error == nil)
        #expect(provider.requests.count == 2)
        let again = String(decoding: provider.requests.last?.httpBody ?? Data(), as: UTF8.self)
        #expect(again.contains("Invoice from Ada"))
    }

    @Test func aPictureGoesWithTheQuestion() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1])
        let picture = try #require(MaxChat.Picture(name: "Cat.png", data: png))
        let encoded = png.base64EncodedString()
        var sent: [MaxEngine: [String: Any]] = [:]
        for (engine, answer) in [(MaxEngine.claudeAPI, claudeAnswer), (.openAIAPI, openAIAnswer), (.geminiAPI, geminiAnswer)] {
            let provider = Provider(.init(text: answer))
            #expect(await collect(MaxAPI(keys: keys, transport: provider).chat(question, engine: engine, pictures: [picture])).error == nil)
            sent[engine] = json(provider.requests.first)
        }
        let claude = (sent[.claudeAPI]?["messages"] as? [[String: Any]])?.first?["content"] as? [[String: Any]]
        #expect((claude?.first?["source"] as? [String: Any])?["data"] as? String == encoded)
        #expect((claude?.last?["text"] as? String)?.contains("Cat.png") == true)
        let openAI = (sent[.openAIAPI]?["input"] as? [[String: Any]])?.first?["content"] as? [[String: Any]]
        #expect(openAI?.last?["image_url"] as? String == "data:image/png;base64,\(encoded)")
        let gemini = (sent[.geminiAPI]?["contents"] as? [[String: Any]])?.first?["parts"] as? [[String: Any]]
        #expect((gemini?.first?["inline_data"] as? [String: Any])?["mime_type"] as? String == "image/png")
    }

    @Test func withoutAKeyNothingIsSent() async {
        let provider = Provider()
        let api = MaxAPI(keys: MaxKeysInMemory(), transport: provider)
        for engine in MaxEngine.allCases { #expect(await collect(api.chat(question, engine: engine)).error == .notInstalled) }
        #expect(provider.requests.isEmpty)
    }

    @Test func leavingTheAnswerStopsTheRequest() async throws {
        let provider = Provider(.init(text: #"data: {"type":"response.output_text.delta","item_id":"a","delta":"Pa"}"#, hangs: true))
        let stream = MaxAPI(keys: keys, transport: provider).chat(question, engine: .openAIAPI)
        let task = Task { for try await _ in stream {} }
        while provider.requests.isEmpty { try await Task.sleep(nanoseconds: 1_000_000) }
        task.cancel()
        _ = await task.result
        for _ in 0..<2000 where !provider.stopped { try await Task.sleep(nanoseconds: 1_000_000) }
        #expect(provider.stopped)
    }

    @Test func aSilentProviderIsGivenUp() async {
        let api = MaxAPI(keys: keys, transport: Provider(.init(text: "data: {}", hangs: true)))
        await #expect(throws: MaxCLIError.timedOut) {
            _ = try await api.ask(Name.self, engine: .claudeAPI, instructions: "i", prompt: "p", schema: .object([]), timeout: 0.05)
        }
    }

    @Test func aPastedKeySaysWhoseItIs() {
        #expect(MaxAPI.key(in: " sk-ant-api03-0123456789abcdef\n")?.engine == .claudeAPI)
        #expect(MaxAPI.key(in: "\"sk-proj-0123456789abcdef\"")?.key == "sk-proj-0123456789abcdef")
        #expect(MaxAPI.key(in: "sk-proj-0123456789abcdef")?.engine == .openAIAPI)
        #expect(MaxAPI.key(in: "AIzaSyA0000000000000000000000000000000")?.engine == .geminiAPI)
        #expect(MaxAPI.key(in: "AQ.Ab00000000000000000000")?.engine == .geminiAPI)
        for other in ["", "sk-ant-", "correct horse battery staple", "hunter2-hunter2-hunter2", "sk-ant-api03 0123456789abcdef"] { #expect(MaxAPI.key(in: other) == nil) }
    }

    @Test func everyKeyedProviderSaysWhereItsKeysAre() {
        for engine in MaxEngine.allCases { #expect((MaxAPI.keyPage(engine) != nil) == MaxEngine.keyed.contains(engine)) }
    }

    @Test func aNewKeyIsTriedBeforeItIsKept() async throws {
        let store = MaxKeysInMemory()
        let list = #"{"data":[{"id":"claude-opus-5-6","display_name":"Claude Opus 5.6"}]}"#
        let provider = Provider(.init(text: list), .init(status: 401))
        let api = MaxAPI(keys: store, transport: provider)
        #expect(try await api.check("sk-ant-new", for: .claudeAPI).map(\.title) == ["Claude Opus 5.6"])
        #expect(provider.requests.first?.value(forHTTPHeaderField: "x-api-key") == "sk-ant-new")
        await #expect(throws: MaxCLIError.signedOut) { _ = try await api.check("sk-ant-bad", for: .claudeAPI) }
        #expect(store.saved().isEmpty)
    }
}

@Suite struct MaxAPIModelTests {
    private func list(_ engine: MaxEngine, _ text: String) -> [MaxModel] { MaxModel.list(engine, api: Data(text.utf8)) ?? [] }

    @Test func claudesModels() {
        let models = list(.claudeAPI, #"""
        {"data":[{"id":"claude-opus-5-5","display_name":"Claude Opus 5.5"},{"id":"claude-opus-5-6","display_name":"Claude Opus 5.6","capabilities":{"effort":{"supported":true,"low":{"supported":true},"high":{"supported":true},"max":{"supported":false}}}},{"id":"claude-haiku-5-5","display_name":"Claude Haiku 5.5"},{"id":"claude-haiku-4-5-20251001","display_name":"Claude Haiku 4.5"}]}
        """#)
        #expect(models.map(\.id) == ["claude-opus-5-6", "claude-haiku-5-5", "claude-opus-5-5", "claude-haiku-4-5-20251001"])
        #expect(models.map(\.isOlder) == [false, false, true, true])
        #expect(models.first?.isDefault == true)
        #expect(models.first?.efforts == ["low", "high"])
    }

    @Test func openAIsModels() {
        let ids = ["gpt-4o", "gpt-6-luna", "gpt-6.2-sol", "gpt-6.1-sol", "gpt-6.3-astra", "gpt-6.2-sol-2026-11-02", "gpt-audio-1.5", "gpt-image-2.6-flare",
                   "gpt-6.2-cyber", "gpt-5.4-mini", "gpt-oss-120b", "text-embedding-3-large", "whisper-1", "chat-latest", "gpt-5.2-pro"]
        let models = list(.openAIAPI, "{\"data\":[" + ids.map { "{\"id\":\"\($0)\"}" }.joined(separator: ",") + "]}")
        #expect(models.filter { !$0.isOlder }.map(\.title) == ["GPT-6 Luna", "GPT-6.2 Sol", "GPT-6.3 Astra"])
        #expect(models.filter(\.isOlder).map(\.title) == ["GPT-6.1 Sol", "GPT-5.4 Mini", "GPT-5.2 Pro"])
        #expect(models.first(where: \.isDefault)?.id == "gpt-6.2-sol")
        #expect(models.last?.efforts == [])
    }

    @Test func geminisModels() {
        func row(_ id: String, _ method: String = "generateContent") -> String {
            "{\"name\":\"models/\(id)\",\"displayName\":\"\(id)\",\"supportedGenerationMethods\":[\"\(method)\"],\"thinking\":true}"
        }
        let models = list(.geminiAPI, "{\"models\":[" + [row("gemini-3.8-flash"), row("gemini-4-neon"), row("gemini-helium"), row("gemini-2.5-flash"), row("gemini-3.8-flash-tts"),
                                                          row("gemini-live-1"), row("gemini-embedding-1", "embedContent"), row("gemma-3"), row("gemini-2.0-flash-001")].joined(separator: ",") + "]}")
        #expect(models.map(\.id) == ["gemini-4-neon", "gemini-helium", "gemini-3.8-flash", "gemini-2.5-flash"])
        #expect(models.map { $0.efforts.isEmpty } == [false, false, false, true])
        #expect(models.first?.isDefault == true)
    }

    @Test func aPlansModelsAreItsOwn() {
        let models = list(.chatGPT, #"{"models":[{"slug":"gpt-6.1-sol","display_name":"GPT-6.1 Sol","visibility":"list"},{"slug":"x","display_name":"X","visibility":"hide"}]}"#)
        #expect(models == [MaxModel(id: "gpt-6.1-sol", title: "GPT-6.1 Sol", isDefault: true)])
    }

    @Test func theDefaultFollowsItsFamily() {
        let models = list(.claudeAPI, #"{"data":[{"id":"claude-sonnet-7"},{"id":"claude-opus-7"},{"id":"claude-haiku-7"}]}"#)
        #expect(MaxModel.preferred(.claudeAPI, .thorough, in: models) == "claude-opus-7")
        #expect(MaxModel.preferred(.claudeAPI, .quick, in: models) == "claude-haiku-7")
        #expect(MaxModel.preferred(.chatGPT, .thorough, in: []) == nil)
        #expect(MaxModel.list(.openAIAPI, api: Data("no".utf8)) == nil)
    }
}

@Suite struct ChatGPTSignInTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let claims: [String: Any] = ["iss": "https://auth.openai.com", "aud": "oaiapp_1", "sub": "person", "email": "someone@example.org", "exp": 1_800_003_600]

    static func saved(expires: TimeInterval = 3600) -> String {
        let record = ChatGPTAccount.Record(client: "oaiapp_1", host: "urn:uuid:h", subject: "person", email: nil, identity: "id", access: "access-1",
                                           refresh: "refresh-1", expires: now.addingTimeInterval(expires))
        return String(decoding: try! JSONEncoder().encode(record), as: UTF8.self)
    }

    private static func attempt(_ known: ChatGPTAccount.Record? = nil) -> ChatGPTSignIn {
        ChatGPTSignIn(port: 1455, known: known, sha256: { Data($0.reversed()) })
    }

    private static func tokens(_ attempt: ChatGPTSignIn, _ changes: [String: Any] = [:], scope: String = ChatGPTSignIn.scopes.joined(separator: " ")) -> String {
        let claims = Self.claims.merging(["nonce": attempt.nonce]) { $1 }.merging(changes) { $1 }
        let identity = "e30." + ChatGPTSignIn.base64URL(try! JSONSerialization.data(withJSONObject: claims)) + ".c2ln"
        return String(decoding: try! JSONSerialization.data(withJSONObject: ["access_token": "access-1", "refresh_token": "refresh-1", "id_token": identity,
                                                                              "expires_in": 3600, "scope": scope]), as: UTF8.self)
    }

    private static func callback(_ attempt: ChatGPTSignIn, _ query: String = "&code=c0de&client_id=oaiapp_1") -> URL {
        URL(string: "http://127.0.0.1:1455/auth/callback?state=\(attempt.state)\(query)")!
    }

    @Test func thePageAsksForThePlan() {
        let attempt = Self.attempt()
        let items = URLComponents(url: attempt.page, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(attempt.page.absoluteString.hasPrefix("https://auth.openai.com/api/accounts/authorize?"))
        #expect(values["client_id"] == "dynamic_agent_client")
        #expect(values["agent_name_hint"] == "Cram")
        #expect(values["redirect_uri"] == "http://127.0.0.1:1455/auth/callback")
        #expect(values["scope"] == "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct")
        #expect(values["code_challenge"] == ChatGPTSignIn.base64URL(Data(attempt.verifier.utf8.reversed())))
        #expect(!attempt.page.absoluteString.contains(attempt.verifier))
        #expect(Set([attempt.state, attempt.nonce, attempt.verifier]).count == 3)
        #expect(attempt.verifier.count == 43)
    }

    @Test func aSignInIsKeptAndUsed() async throws {
        let attempt = Self.attempt(), store = MaxKeysInMemory()
        let provider = Provider(.init(text: Self.tokens(attempt)), .init(text: openAIAnswer))
        let api = MaxAPI(keys: store, transport: provider, now: { Self.now })
        let record = try await api.finish(attempt, callback: Self.callback(attempt))
        #expect(record.email == "someone@example.org")
        #expect(store.saved() == [.chatGPT])
        #expect("\(record)" == "ChatGPT sign-in")
        #expect(String(reflecting: record) == "ChatGPT sign-in")
        let form = String(decoding: provider.requests.first?.httpBody ?? Data(), as: UTF8.self)
        #expect(form.contains("grant_type=authorization_code&client_id=oaiapp_1&code=c0de&code_verifier=\(attempt.verifier)"))
        #expect(await collect(api.chat(question, engine: .chatGPT, choice: .init(model: "gpt-6.1-sol"), maximumTokens: 10)).error == nil)
        #expect(provider.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        // A plan takes no limit.
        #expect(json(provider.requests.last)["max_output_tokens"] == nil)
        // Signing in again names the same app.
        let again = Self.attempt(await api.chatGPTRecord())
        #expect(again.page.absoluteString.contains("client_id=oaiapp_1") && again.page.absoluteString.contains("id_token_hint="))
        #expect(again.host == attempt.host)
    }

    @Test func theBrowsersWayBackIsRead() {
        let attempt = Self.attempt()
        func read(_ line: String) -> URL? { attempt.callback(in: Data((line + "\r\nHost: 127.0.0.1:1455\r\n\r\n").utf8)) }
        #expect(read("GET /auth/callback?state=\(attempt.state)&code=c0de&client_id=oaiapp_1 HTTP/1.1") == Self.callback(attempt))
        #expect(read("GET /favicon.ico HTTP/1.1") == nil)
        #expect(read("POST /auth/callback?code=c HTTP/1.1") == nil)
        #expect(read("GET /auth/callbacks?code=c HTTP/1.1") == nil)
        #expect(attempt.callback(in: Data("GET /auth/callback?code=c".utf8)) == nil, "the line isn't whole yet")
        let page = String(decoding: ChatGPTSignIn.reply("<b> & done"), as: UTF8.self)
        #expect(page.hasPrefix("HTTP/1.1 200") && page.contains("&lt;b> &amp; done"))
        #expect(String(decoding: ChatGPTSignIn.reply(nil), as: UTF8.self).hasPrefix("HTTP/1.1 404"))
    }

    @Test func onlyTheAnswerToThisTryCounts() async throws {
        let attempt = Self.attempt(), other = Self.attempt()
        let api = MaxAPI(keys: MaxKeysInMemory(), transport: Provider(), now: { Self.now })
        await #expect(throws: ChatGPTSignIn.Failure.invalid) { try await api.finish(attempt, callback: Self.callback(other)) }
        await #expect(throws: ChatGPTSignIn.Failure.invalid) { try await api.finish(attempt, callback: Self.callback(attempt, "&code=c0de")) }
        await #expect(throws: ChatGPTSignIn.Failure.refused) { try await api.finish(attempt, callback: Self.callback(attempt, "&error=access_denied")) }
        let known = try JSONDecoder().decode(ChatGPTAccount.Record.self, from: Data(Self.saved().utf8))
        let again = Self.attempt(known)
        await #expect(throws: ChatGPTSignIn.Failure.invalid) { try await api.finish(again, callback: Self.callback(again, "&code=c0de&client_id=oaiapp_2")) }
    }

    @Test func aWrongIdentityIsRefused() async throws {
        for change: [String: Any] in [["nonce": "x"], ["aud": "x"], ["iss": "https://example.org"], ["exp": 1_700_000_000]] {
            let attempt = Self.attempt(), store = MaxKeysInMemory()
            let api = MaxAPI(keys: store, transport: Provider(.init(text: Self.tokens(attempt, change))), now: { Self.now })
            await #expect(throws: ChatGPTSignIn.Failure.invalid) { try await api.finish(attempt, callback: Self.callback(attempt)) }
            #expect(store.saved().isEmpty)
        }
        let attempt = Self.attempt()
        let api = MaxAPI(keys: MaxKeysInMemory(), transport: Provider(.init(text: Self.tokens(attempt, scope: "openid email"))), now: { Self.now })
        await #expect(throws: ChatGPTSignIn.Failure.noPlanUse) { try await api.finish(attempt, callback: Self.callback(attempt)) }
    }

    @Test func anOldTokenIsRenewedOnce() async {
        let store = MaxKeysInMemory([.chatGPT: Self.saved(expires: 30)])
        let provider = Provider(.init(text: #"{"access_token":"access-2","refresh_token":"refresh-2","expires_in":3600}"#), .init(text: openAIAnswer), .init(text: openAIAnswer))
        let api = MaxAPI(keys: store, transport: provider, now: { Self.now })
        async let one = collect(api.chat(question, engine: .chatGPT, choice: .init(model: "m")))
        async let two = collect(api.chat(question, engine: .chatGPT, choice: .init(model: "m")))
        let errors = await [one.error, two.error]
        #expect(errors == [nil, nil])
        #expect(provider.requests.filter { $0.url?.host == "auth.openai.com" }.count == 1)
        #expect(provider.requests.dropFirst().allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer access-2" })
        #expect(store.read(.chatGPT)?.contains("refresh-2") == true)
    }

    @Test func onlyARefusalEndsTheSignIn() async {
        for (status, expected) in [(400, MaxCLIError.signedOut), (503, .busy)] {
            let store = MaxKeysInMemory([.chatGPT: Self.saved(expires: 0)])
            let got = await collect(MaxAPI(keys: store, transport: Provider(.init(status: status, text: "{}")), now: { Self.now }).chat(question, engine: .chatGPT))
            #expect(got.error == expected)
            #expect(store.saved() == [.chatGPT])
        }
    }

    @Test func signingOutForgetsItAlsoOffline() async throws {
        let store = MaxKeysInMemory([.chatGPT: Self.saved()])
        let provider = Provider(.init(error: URLError(.notConnectedToInternet)))
        #expect(try await MaxAPI(keys: store, transport: provider, now: { Self.now }).signOutOfChatGPT() == false)
        #expect(store.saved().isEmpty)
        #expect(provider.requests.first?.url?.path == "/api/accounts/oauth/revoke")
    }
}

#if canImport(Security)
/// The real Keychain, under a name no app uses.
@Suite struct MaxKeychainTests {
    @Test func aKeyIsKeptChangedAndTakenAway() throws {
        let keychain = MaxKeychain(service: "Cra AI keys test \(UUID().uuidString)")
        defer { for engine in keychain.saved() { try? keychain.remove(engine) } }
        #expect(keychain.saved().isEmpty)
        #expect(try keychain.read(.claudeAPI) == nil)
        do { try keychain.save("one", for: .claudeAPI) } catch let failure as MaxKeychain.Failure where [-25307, -25308, -34018].contains(failure.status) {
            return // A test run without a Keychain: none, locked, or no right to it (the iPhone simulator without an app).
        }
        try keychain.save("two", for: .claudeAPI)
        try keychain.save("three", for: .chatGPT)
        #expect(try keychain.read(.claudeAPI) == "two")
        #expect(keychain.saved() == [.claudeAPI, .chatGPT])
        try keychain.remove(.claudeAPI)
        try keychain.remove(.claudeAPI)
        #expect(keychain.saved() == [.chatGPT])
    }
}
#endif
