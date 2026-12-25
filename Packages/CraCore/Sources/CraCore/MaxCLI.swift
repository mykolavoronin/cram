import Foundation
import Observation

#if os(macOS)
/// Max's requests through an installed AI command-line tool instead of Apple Intelligence (`MaxEngine`). Every Max feature
/// asks `isOn` before it asks the Mac's own model. Nothing runs while Apple Intelligence is picked.
@MainActor @Observable
public final class MaxCLI {
    public static let shared = MaxCLI()

    public private(set) var engine: MaxEngine = .appleIntelligence
    /// The tools found on this Mac, and where.
    public private(set) var installed: [MaxEngine: String] = [:]
    /// What went wrong with the last request, for Settings; an answer clears it.
    public private(set) var problem: MaxCLIError?

    /// The models each tool offers, once `loadModels` has asked it.
    public internal(set) var models: [MaxEngine: [MaxModel]] = [:]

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
                now: @escaping () -> Date = Date.init) {
        self.directories = directories ?? {
            MaxEngine.searchDirectories(home: NSHomeDirectory(), path: ProcessInfo.processInfo.environment["PATH"]) {
                (try? FileManager.default.contentsOfDirectory(atPath: $0)) ?? []
            }
        }
        self.timeout = timeout
        self.home = home
        self.now = now
    }

    /// A tool answers Max, not Apple Intelligence.
    public var isOn: Bool { engine != .appleIntelligence }
    public var isReady: Bool { installed[engine] != nil }

    public func use(_ engine: MaxEngine) {
        if engine != self.engine {
            self.engine = engine
            problem = nil
            pausedUntil = nil
        }
        refresh()
    }

    /// Looks for the tools again: one may have been installed or removed since.
    public func refresh() {
        let found = MaxEngine.installed(in: directories(), isExecutable: FileManager.default.isExecutableFile)
        if found != installed { installed = found }
    }

    public func ask<Answer: Decodable>(_ type: Answer.Type, instructions: String, prompt: String, schema: MaxSchema,
                                       depth: MaxCLIRequest.Depth = .quick) async throws -> Answer {
        let request = MaxCLIRequest(instructions: instructions, prompt: prompt, schema: schema, depth: depth)
        let engine = engine
        do {
            guard let executable = installed[engine] else { throw MaxCLIError.notInstalled }
            if depth == .quick, let pausedUntil, now() < pausedUntil { throw problem ?? .failed }
            try await takeTurn()
            defer { endTurn() }
            let result = try await MaxCLIProcess.run(executable, MaxCLIInvocation(engine, request), directories: directories(), timeout: timeout,
                                                     home: home)
            let data = try MaxCLIOutput.answer(engine, status: result.status, output: result.output, errors: result.errors)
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
