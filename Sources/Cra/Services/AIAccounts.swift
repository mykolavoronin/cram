import CryptoKit
import Foundation
import Network

/// Settings ▸ Max ▸ "Your AI accounts": the keys and the ChatGPT sign-in Max may run on (`MaxAPI`). A key is tried at its
/// provider first and kept only when that accepts it.
@MainActor @Observable
final class AIAccounts {
    static let shared = AIAccounts(cli: .shared)

    /// Why the last key or sign-in wasn't kept.
    private(set) var problem: String?
    private(set) var isAdding = false
    private(set) var isSigningIn = false
    /// The ChatGPT account's address.
    private(set) var email: String?

    @ObservationIgnored private let cli: MaxCLI
    @ObservationIgnored private var signIn: Task<Void, Never>?

    init(cli: MaxCLI) { self.cli = cli }

    func has(_ engine: MaxEngine) -> Bool { cli.has(engine) }

    func appeared() {
        problem = nil
        cli.refresh()
        Task { email = await cli.api.chatGPTRecord()?.email }
    }

    /// True once the key is kept.
    func add(_ pasted: String) async -> Bool {
        guard !isAdding else { return false }
        guard let (engine, key) = MaxAPI.key(in: pasted) else {
            problem = L10n.tr("This isn’t a key from Claude, OpenAI or Gemini.")
            return false
        }
        isAdding = true
        problem = nil
        defer { isAdding = false }
        do {
            let models = try await cli.api.check(key, for: engine)
            try cli.keep(key, for: engine, models: models)
            return true
        } catch {
            problem = (error as? MaxCLIError).flatMap { MaxMasterSwitch.problem(engine, $0) } ?? Self.keychainProblem
            return false
        }
    }

    func remove(_ engine: MaxEngine) {
        problem = nil
        do { try cli.remove(engine) } catch { problem = Self.keychainProblem }
    }

    /// `open` shows OpenAI's page. It comes back to a listener on this Mac, which only this sign-in has.
    func continueWithChatGPT(open: @escaping (String) -> Void) {
        cancelSignIn()
        problem = nil
        isSigningIn = true
        signIn = Task {
            do {
                let listener = LoopbackListener()
                defer { listener.stop() }
                let port = try await listener.start()
                let attempt = ChatGPTSignIn(port: port, known: await cli.api.chatGPTRecord(), sha256: { Data(SHA256.hash(data: $0)) })
                open(attempt.page.absoluteString)
                let callback = try await listener.next(reply: L10n.tr("You can go back to Settings now.")) { attempt.callback(in: $0) }
                let record = try await cli.api.finish(attempt, callback: callback)
                try Task.checkCancellation()
                email = record.email
                cli.refresh()
                await cli.loadModels(.chatGPT)
            } catch is CancellationError {
                return
            } catch let failure as ChatGPTSignIn.Failure {
                problem = failure.sentence
            } catch {
                problem = MaxMasterSwitch.problem(.chatGPT, error as? MaxCLIError ?? .failed)
            }
            isSigningIn = false
        }
    }

    func cancelSignIn() {
        signIn?.cancel()
        signIn = nil
        isSigningIn = false
    }

    func signOutOfChatGPT() {
        problem = nil
        Task {
            do {
                if try await !cli.api.signOutOfChatGPT() {
                    problem = L10n.tr("You’re signed out here, but ChatGPT couldn’t be told. You can disconnect Cram in ChatGPT’s settings.")
                }
                email = nil
            } catch {
                problem = Self.keychainProblem
            }
            cli.refresh()
        }
    }

    private static var keychainProblem: String { L10n.tr("Your Mac’s Keychain didn’t allow this. Try again.") }
}

/// Waits on 127.0.0.1, which other computers can't reach, for the browser to come back from a sign-in.
final class LoopbackListener: @unchecked Sendable {
    private let queue = DispatchQueue(label: "cra.loopback-listener")
    // All of it is used on `queue` only.
    private var listener: NWListener?
    private var waiting: CheckedContinuation<URL, Error>?
    private var isStopped = false

    /// Listens on a free port.
    func start() async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.listener = listener
                var isAnswered = false
                func answer(_ result: Result<UInt16, Error>) {
                    guard !isAnswered else { return }
                    isAnswered = true
                    continuation.resume(with: result)
                }
                listener.newConnectionHandler = { $0.cancel() }
                listener.stateUpdateHandler = { state in
                    switch state {
                    case .ready: answer(listener.port.map { .success($0.rawValue) } ?? .failure(MaxCLIError.failed))
                    case .failed(let error): answer(.failure(error))
                    case .cancelled: answer(.failure(CancellationError()))
                    default: break
                    }
                }
                listener.start(queue: self.queue)
            }
        }
    }

    /// The first request `read` takes, answered with a page that says `reply`. Ends when its task is cancelled.
    func next(reply: String, read: @escaping (Data) -> URL?) async throws -> URL {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    guard !self.isStopped, let listener = self.listener else { return continuation.resume(throwing: CancellationError()) }
                    self.waiting = continuation
                    listener.newConnectionHandler = { connection in
                        connection.start(queue: self.queue)
                        self.receive(connection, Data(), reply: reply, read: read)
                    }
                }
            }
        } onCancel: {
            stop()
        }
    }

    private func receive(_ connection: NWConnection, _ earlier: Data, reply: String, read: @escaping (Data) -> URL?) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, isComplete, error in
            let request = earlier + (data ?? Data())
            let found = read(request)
            // Its first line isn't whole yet.
            if found == nil, !request.contains(0x0D), request.count < 32_768, !isComplete, error == nil {
                return self.receive(connection, request, reply: reply, read: read)
            }
            connection.send(content: ChatGPTSignIn.reply(found == nil ? nil : reply), completion: .contentProcessed { _ in
                connection.cancel()
                guard let found else { return }
                self.waiting?.resume(returning: found)
                self.waiting = nil
            })
        }
    }

    func stop() {
        queue.async {
            self.isStopped = true
            self.listener?.cancel()
            self.listener = nil
            self.waiting?.resume(throwing: CancellationError())
            self.waiting = nil
        }
    }
}
