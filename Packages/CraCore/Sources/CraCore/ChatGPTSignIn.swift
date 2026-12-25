import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// "Continue with ChatGPT": Max and its chat on the person's own ChatGPT plan, through the sign-in OpenAI offers to open-source
/// and locally hosted apps (developers.openai.com/siwc/token-sharing-open-source). One value is one try. The app
/// listens on 127.0.0.1, opens `page` in a browser, and hands the address that comes back to `finish`. The password is only
/// ever typed on OpenAI's page.
public struct ChatGPTSignIn: Equatable, Sendable {
    /// The path the browser comes back to; only the port may differ between tries.
    public static let callbackPath = "/auth/callback"
    static let scopes = ["openid", "profile", "email", "offline_access", "resource.invoke", "chatgpt.tokens.use.direct"]
    static let resource = "https://api.openai.com/v1"
    static let issuer = "https://auth.openai.com"
    /// Stands for an app OpenAI doesn't know yet on this device. The answer brings the app's own.
    static let newClient = "dynamic_agent_client"
    /// Where the person sees and limits what apps use of the plan.
    public static let usagePage = "https://chatgpt.com/settings/usage"

    public enum Failure: Error, Equatable, Sendable {
        /// The person said no on OpenAI's page.
        case refused
        /// They signed in but didn't allow the plan's use, or the plan doesn't have it.
        case noPlanUse
        /// The answer isn't one to this try.
        case invalid

        /// One sentence for the person.
        public var sentence: String {
            switch self {
            case .refused: L10n.tr("ChatGPT wasn’t connected.")
            case .noPlanUse: L10n.tr("This ChatGPT account doesn’t let other apps use its plan. Try again and allow it, or add a key.")
            case .invalid: L10n.tr("The ChatGPT sign-in didn’t finish. Try again.")
            }
        }
    }

    let redirect: String
    let state: String
    let nonce: String
    let verifier: String
    let challenge: String
    let host: String
    let known: ChatGPTAccount.Record?

    /// `port`: where the app listens. `known`: the sign-in from before (`MaxAPI.chatGPTRecord`), so OpenAI finds the same app again.
    public init(port: UInt16, known: ChatGPTAccount.Record? = nil, sha256: (Data) -> Data,
                random: () -> Data = { Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }) }, uuid: UUID = UUID()) {
        redirect = "http://127.0.0.1:\(port)\(Self.callbackPath)"
        state = Self.base64URL(random())
        nonce = Self.base64URL(random())
        verifier = Self.base64URL(random())
        challenge = Self.base64URL(sha256(Data(verifier.utf8)))
        host = known?.host ?? "urn:uuid:\(uuid.uuidString.lowercased())"
        self.known = known
    }

    /// OpenAI's page.
    public var page: URL {
        var items = [("client_id", known?.client ?? Self.newClient), ("ext_agent_host_id", host), ("response_type", "code"), ("redirect_uri", redirect),
                     ("scope", Self.scopes.joined(separator: " ")), ("resource", Self.resource), ("state", state), ("nonce", nonce),
                     ("code_challenge_method", "S256"), ("code_challenge", challenge)]
        if let known { items.append(("id_token_hint", known.identity)) } else { items.append(("agent_name_hint", "Cram")) }
        return URL(string: "\(Self.issuer)/api/accounts/authorize?" + Self.form(items))!
    }

    /// The address in what the browser sent to the app's listener, once its first line is whole; nil for anything but the
    /// way back, such as the browser asking for an icon.
    public func callback(in request: Data) -> URL? {
        guard request.count < 32_768, let end = request.firstIndex(of: 0x0D) else { return nil }
        let words = String(decoding: request[request.startIndex..<end], as: UTF8.self).split(separator: " ")
        guard words.count == 3, words[0] == "GET", words[1].split(separator: "?").first.map(String.init) == Self.callbackPath else { return nil }
        return URL(string: "\(redirect.dropLast(Self.callbackPath.count))\(words[1])")
    }

    /// What the listener sends back: a page with one sentence, or that there is nothing.
    public static func reply(_ sentence: String?) -> Data {
        guard let sentence else { return Data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8) }
        let text = sentence.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        let page = """
        <!doctype html><meta charset="utf-8"><meta name="color-scheme" content="light dark"><meta name="referrer" content="no-referrer"><title>Cram</title>\
        <body style="font:17px -apple-system,system-ui,sans-serif;display:grid;place-items:center;height:90vh;margin:0;text-align:center"><p>\(text)</p>\
        <script>history.replaceState(null,"","/")</script>
        """
        return Data("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nContent-Length: \(page.utf8.count)\r\nConnection: close\r\n\r\n\(page)".utf8)
    }

    /// The code in the address the browser came back to, and the app's own name at OpenAI.
    func answer(_ callback: URL) throws -> (code: String, client: String) {
        guard let parts = URLComponents(url: callback, resolvingAgainstBaseURL: false), parts.path == Self.callbackPath else { throw Failure.invalid }
        // A query writes a space as "+"; none of the values used here has either.
        var values: [String: String] = [:]
        for item in parts.queryItems ?? [] where values[item.name] == nil { values[item.name] = item.value }
        guard values["state"] == state else { throw Failure.invalid }
        if let error = values["error"] { throw error == "access_denied" ? Failure.refused : Failure.invalid }
        guard let code = values["code"], !code.isEmpty else { throw Failure.invalid }
        let client = values["client_id"] ?? known?.client
        guard let client, !client.isEmpty, client != Self.newClient, known == nil || known?.client == client else { throw Failure.invalid }
        return (code, client)
    }

    func exchange(code: String, client: String) -> URLRequest {
        Self.tokenRequest([("grant_type", "authorization_code"), ("client_id", client), ("code", code), ("code_verifier", verifier),
                           ("redirect_uri", redirect), ("resource", Self.resource)])
    }

    /// What OpenAI gave for the code. The identity token comes straight from OpenAI over TLS, which stands in for checking its
    /// signature (OpenID Connect Core 3.1.3.7, step 6); who it is for and from is checked here.
    func record(_ body: Data, client: String, now: Date) throws -> ChatGPTAccount.Record {
        guard let tokens = try? JSONDecoder().decode(ChatGPTAccount.Tokens.self, from: body), let refresh = tokens.refresh_token,
              let identity = tokens.id_token, let claims = Self.claims(identity) else { throw Failure.invalid }
        let audience = claims["aud"] as? [String] ?? [claims["aud"] as? String].compactMap { $0 }
        guard claims["iss"] as? String == Self.issuer, audience.contains(client), claims["nonce"] as? String == nonce,
              let expiry = claims["exp"] as? Double, expiry > now.timeIntervalSince1970 - 60, let subject = claims["sub"] as? String,
              known == nil || known?.subject == subject else { throw Failure.invalid }
        guard tokens.scope?.split(separator: " ").contains("chatgpt.tokens.use.direct") == true else { throw Failure.noPlanUse }
        return .init(client: client, host: host, subject: subject, email: claims["email"] as? String, identity: identity,
                     access: tokens.access_token, refresh: refresh, expires: now.addingTimeInterval(tokens.expires_in ?? 3600))
    }

    static func tokenRequest(_ items: [(String, String)], path: String = "token") -> URLRequest {
        var request = URLRequest(url: URL(string: "\(issuer)/api/accounts/oauth/\(path)")!, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form(items).utf8)
        return request
    }

    private static func form(_ items: [(String, String)]) -> String {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return items.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: plain) ?? "")" }.joined(separator: "&")
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func claims(_ token: String) -> [String: Any]? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var text = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        return Data(base64Encoded: text).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
    }
}

/// The signed-in ChatGPT account. A token lasts an hour; the next one is fetched here, once for everybody who waits, since
/// each refresh ends the one before.
public actor ChatGPTAccount {
    /// Kept in the Keychain as one text (`MaxKeyStore`).
    public struct Record: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
        public let client: String
        /// This device, as OpenAI knows it.
        public let host: String
        let subject: String
        public let email: String?
        let identity: String
        var access: String
        var refresh: String
        var expires: Date

        public var description: String { "ChatGPT sign-in" }
        public var debugDescription: String { description }
    }

    struct Tokens: Decodable {
        let access_token: String
        let refresh_token: String?
        let id_token: String?
        let expires_in: Double?
        let scope: String?
    }

    private let keys: MaxKeyStore
    private let transport: MaxAPITransport
    private let now: @Sendable () -> Date
    private var refreshing: Task<String, Error>?

    init(keys: MaxKeyStore, transport: MaxAPITransport, now: @escaping @Sendable () -> Date) {
        self.keys = keys
        self.transport = transport
        self.now = now
    }

    func record() throws -> Record? {
        try keys.read(.chatGPT).flatMap { try? JSONDecoder().decode(Record.self, from: Data($0.utf8)) }
    }

    private func keep(_ record: Record) throws {
        try keys.save(String(decoding: JSONEncoder().encode(record), as: UTF8.self), for: .chatGPT)
    }

    func signIn(_ attempt: ChatGPTSignIn, callback: URL) async throws -> Record {
        let (code, client) = try attempt.answer(callback)
        let (status, body) = try await transport.data(for: attempt.exchange(code: code, client: client))
        guard status == 200 else { throw ChatGPTSignIn.Failure.invalid }
        let record = try attempt.record(body, client: client, now: now())
        try keep(record)
        return record
    }

    /// Forgets the sign-in here, also when OpenAI can't be told: then false, and it stays in ChatGPT's own settings.
    func signOut() async throws -> Bool {
        let record = try record()
        refreshing?.cancel()
        try keys.remove(.chatGPT)
        guard let record else { return true }
        let request = ChatGPTSignIn.tokenRequest([("token", record.refresh), ("token_type_hint", "refresh_token"), ("client_id", record.client)], path: "revoke")
        return (try? await transport.data(for: request))?.status == 200
    }

    func token() async throws -> String {
        if let refreshing { return try await refreshing.value }
        guard let record = try record() else { throw MaxCLIError.notInstalled }
        if record.expires.timeIntervalSince(now()) > 120 { return record.access }
        let task = Task { try await refresh(record) }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    private func refresh(_ old: Record) async throws -> String {
        let (status, body) = try await transport.data(for: ChatGPTSignIn.tokenRequest([
            ("grant_type", "refresh_token"), ("client_id", old.client), ("refresh_token", old.refresh), ("resource", ChatGPTSignIn.resource)]))
        guard status == 200, let tokens = try? JSONDecoder().decode(Tokens.self, from: body) else {
            // Only a refused token ends the sign-in, not a server that is down.
            throw (400...403).contains(status) ? MaxCLIError.signedOut : MaxCLIError.busy
        }
        // Signed out, or in as somebody else, meanwhile.
        guard try record()?.refresh == old.refresh else { throw CancellationError() }
        var new = old
        new.access = tokens.access_token
        new.refresh = tokens.refresh_token ?? old.refresh
        new.expires = now().addingTimeInterval(tokens.expires_in ?? 3600)
        try keep(new)
        return new.access
    }
}

extension MaxAPI {
    /// The ChatGPT account signed in here, for its address in Settings and for signing in again.
    public func chatGPTRecord() async -> ChatGPTAccount.Record? { try? await chatGPT.record() }

    /// Finishes a sign-in with the address the browser came back to. It throws a `ChatGPTSignIn.Failure` or a `MaxCLIError`.
    @discardableResult
    public func finish(_ attempt: ChatGPTSignIn, callback: URL) async throws -> ChatGPTAccount.Record {
        do {
            return try await chatGPT.signIn(attempt, callback: callback)
        } catch let error as ChatGPTSignIn.Failure {
            throw error
        } catch {
            throw Self.kind(error)
        }
    }

    /// False when OpenAI couldn't be told; the sign-in is forgotten here all the same.
    @discardableResult
    public func signOutOfChatGPT() async throws -> Bool { try await chatGPT.signOut() }
}
