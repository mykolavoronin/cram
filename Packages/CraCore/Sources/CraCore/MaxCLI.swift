import Foundation
import Observation

#if os(macOS)
/// Max's requests through an installed AI command-line tool, or a provider's API (`MaxAPI`), instead of Apple Intelligence
/// (`MaxEngine`). Every Max feature asks `isOn` before it asks the Mac's own model. Nothing runs while Apple Intelligence is picked.
@MainActor @Observable
public final class MaxCLI {
    public static let shared = MaxCLI()

    public private(set) var engine: MaxEngine = .appleIntelligence
    /// The tools found on this Mac, and where.
    public private(set) var installed: [MaxEngine: String] = [:]
    /// The providers whose key or sign-in is in the Keychain.
    public private(set) var keyed: Set<MaxEngine> = []
    /// What went wrong with the last request, for Settings; an answer clears it.
    public private(set) var problem: MaxCLIError?

    /// The models each tool offers, once `loadModels` has asked it.
    public internal(set) var models: [MaxEngine: [MaxModel]] = [:]

    @ObservationIgnored public let api: MaxAPI
    @ObservationIgnored let directories: () -> [String]
    @ObservationIgnored let timeout: TimeInterval
    /// The person's own, where a tool's sign-in is.
    @ObservationIgnored let home: String
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var pausedUntil: Date?
    @ObservationIgnored private var running = 0
    @ObservationIgnored private var waiting: [(id: UUID, resume: CheckedContinuation<Void, Never>)] = []

    /// Each request is a process of its own: a folder of pinned tabs must not start dozens at once.
    static let maximumRunning = 3
    /// How long background requests rest after a failure that lasts, such as a tool that is signed out.
    static let pause: TimeInterval = 60

    public init(directories: (() -> [String])? = nil, timeout: TimeInterval = 75, home: String = NSHomeDirectory(),
                api: MaxAPI = MaxAPI(), now: @escaping () -> Date = Date.init) {
        self.directories = directories ?? {
            MaxEngine.searchDirectories(home: NSHomeDirectory(), path: ProcessInfo.processInfo.environment["PATH"]) {
                (try? FileManager.default.contentsOfDirectory(atPath: $0)) ?? []
            }
        }
        self.timeout = timeout
        self.home = home
        self.api = api
        self.now = now
    }

    /// A tool or a provider answers Max, not Apple Intelligence.
    public var isOn: Bool { engine != .appleIntelligence }
    public var isReady: Bool { has(engine) }
    public func has(_ engine: MaxEngine) -> Bool { installed[engine] != nil || keyed.contains(engine) }
    /// What could answer a chat now, the installed tools first.
    public var available: [MaxEngine] { MaxEngine.allCases.filter(has) }

    public func use(_ engine: MaxEngine) {
        if engine != self.engine {
            self.engine = engine
            problem = nil
            pausedUntil = nil
        }
        refresh()
    }

    /// Looks for the tools and keys again: one may have been installed, added or removed since.
    public func refresh() {
        let found = MaxEngine.installed(in: directories(), isExecutable: FileManager.default.isExecutableFile)
        if found != installed { installed = found }
        let keys = api.keys.saved()
        if keys != keyed { keyed = keys }
    }

    /// Keeps a key, or a sign-in, that the provider has accepted (`MaxAPI.check`).
    public func keep(_ secret: String, for engine: MaxEngine, models list: [MaxModel] = []) throws {
        try api.keys.save(secret, for: engine)
        if !list.isEmpty { models[engine] = list }
        forget(engine)
    }

    /// Takes a key off this Mac.
    public func remove(_ engine: MaxEngine) throws {
        try api.keys.remove(engine)
        models[engine] = nil
        forget(engine)
    }

    /// What went wrong belonged to the key before.
    private func forget(_ engine: MaxEngine) {
        if engine == self.engine { problem = nil; pausedUntil = nil }
        refresh()
    }

    public func ask<Answer: Decodable>(_ type: Answer.Type, instructions: String, prompt: String, schema: MaxSchema,
                                       depth: MaxCLIRequest.Depth = .quick) async throws -> Answer {
        let request = MaxCLIRequest(instructions: instructions, prompt: prompt, schema: schema, depth: depth)
        let engine = engine
        do {
            guard has(engine) else { throw MaxCLIError.notInstalled }
            if depth == .quick, let pausedUntil, now() < pausedUntil { throw problem ?? .failed }
            try await takeTurn()
            defer { endTurn() }
            let data: Data
            if let executable = installed[engine] {
                let result = try await MaxCLIProcess.run(executable, MaxCLIInvocation(engine, request), directories: directories(),
                                                         timeout: timeout, home: home)
                data = try MaxCLIOutput.answer(engine, status: result.status, output: result.output, errors: result.errors)
            } else {
                if models[engine] == nil { await loadModels(engine) }
                data = try await api.answer(request, engine: engine, models: models[engine] ?? [], timeout: timeout)
            }
            guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw MaxCLIError.failed }
            if engine == self.engine { problem = nil; pausedUntil = nil }
            return answer
        } catch let error as CancellationError {
            throw error
        } catch {
            let kind = error as? MaxCLIError ?? .failed
            if engine == self.engine {
                if problem != kind { problem = kind }
                if kind.isLasting, pausedUntil.map({ $0.isAtOrBefore(now()) }) ?? true { pausedUntil = now().addingTimeInterval(Self.pause) }
            }
            throw kind
        }
    }

    private func takeTurn() async throws {
        try Task.checkCancellation()
        if running < Self.maximumRunning { running += 1; return }
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiting.append((id, $0)) }
        } onCancel: {
            Task { @MainActor in self.leaveQueue(id) }
        }
        // Resumed with a turn, or by its cancellation; either way it holds one to give back.
        if Task.isCancelled { endTurn(); throw CancellationError() }
    }

    private func leaveQueue(_ id: UUID) {
        guard let i = waiting.firstIndex(where: { $0.id == id }) else { return }
        running += 1
        waiting.remove(at: i).resume.resume()
    }

    private func endTurn() {
        running -= 1
        guard running < Self.maximumRunning, !waiting.isEmpty else { return }
        running += 1
        waiting.removeFirst().resume.resume()
    }
}
#endif
