import Foundation

// Process is macOS only: CraCore builds for the iPhone too.
#if os(macOS)
/// Runs one command-line tool to its end in an empty folder of its own, which goes afterwards. Its waits are on threads of
/// their own: on the shared queues a few tools at once held every worker, and an answer already printed was never read.
enum MaxCLIProcess {
    struct Result: Sendable {
        let status: Int32
        let output: String
        let errors: String
    }

    static func run(_ executable: String, _ invocation: MaxCLIInvocation, directories: [String], timeout: TimeInterval,
                    home: String = NSHomeDirectory()) async throws -> Result {
        let child = Child()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                Thread.detachNewThread {
                    continuation.resume(with: Swift.Result { try runNow(executable, invocation, directories, timeout, home, child) })
                }
            }
        } onCancel: { child.stop(.cancelled) }
    }

    private static func runNow(_ executable: String, _ invocation: MaxCLIInvocation, _ directories: [String],
                               _ timeout: TimeInterval, _ realHome: String, _ child: Child) throws -> Result {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("cra-max-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: folder) }
        for (name, text) in invocation.files { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
        var variables = invocation.environment
        if let home = invocation.home {
            let own = folder.appendingPathComponent("home"), real = URL(fileURLWithPath: realHome).appendingPathComponent(home.folder)
            try files.createDirectory(at: own.appendingPathComponent(home.folder), withIntermediateDirectories: true)
            for name in home.links where files.fileExists(atPath: real.appendingPathComponent(name).path) {
                try files.createSymbolicLink(at: own.appendingPathComponent(home.folder).appendingPathComponent(name),
                                             withDestinationURL: real.appendingPathComponent(name))
            }
            variables[home.variable] = own.path
        }

        let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = invocation.arguments
        process.currentDirectoryURL = folder
        // Tools installed with npm start with `env node`, which is beside them or in another of the searched folders.
        let own = (executable as NSString).deletingLastPathComponent
        process.environment = ProcessInfo.processInfo.environment
            .merging(["PATH": ([own] + directories.filter { $0 != own }).joined(separator: ":")]) { $1 }
            .merging(variables) { $1 }
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        // A tool that quits without reading its input must not take Cra with it.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        let ended = ProcessExit(process)
        try child.start(process)
        let watchdog = DispatchWorkItem { child.stop(.timedOut) }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        defer { watchdog.cancel() }

        let out = Reader(output.fileHandleForReading), err = Reader(errors.fileHandleForReading)
        Thread.detachNewThread {
            try? input.fileHandleForWriting.write(contentsOf: Data(invocation.input.utf8))
            try? input.fileHandleForWriting.close()
        }
        ended.wait()
        child.ended()
        // A process the tool left behind can hold the pipes open; what came until now is the answer.
        let texts = (out.text(within: 1), err.text(within: 1))
        switch child.reason {
        case .cancelled: throw CancellationError()
        case .timedOut: throw MaxCLIError.timedOut
        case nil: return Result(status: process.terminationStatus, output: texts.0, errors: texts.1)
        }
    }

    /// The running process, which a cancelled task or the timeout stops from another thread, also before it started.
    private final class Child: @unchecked Sendable {
        enum Reason { case cancelled, timedOut }
        private let lock = NSLock()
        private var process: Process?
        private var stopped: Reason?

        var reason: Reason? { lock.withLock { stopped } }

        func start(_ process: Process) throws {
            try lock.withLock {
                if stopped != nil { throw CancellationError() }
                try process.run()
                self.process = process
            }
        }

        func ended() { lock.withLock { process = nil } }

        func stop(_ reason: Reason) {
            lock.withLock {
                guard stopped == nil else { return }
                stopped = reason
                process?.terminate()
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [self] in
                lock.withLock { if let process, process.isRunning { kill(process.processIdentifier, SIGKILL) } }
            }
        }
    }

    /// Reads a pipe to its end beside the others: a full one would hold the tool up.
    private final class Reader: @unchecked Sendable {
        private static let limit = 4 * 1024 * 1024
        private let lock = NSLock()
        private let done = DispatchSemaphore(value: 0)
        private var data = Data()

        init(_ handle: FileHandle) {
            Thread.detachNewThread { [self] in
                while let part = try? handle.read(upToCount: 65536), !part.isEmpty {
                    lock.withLock { if data.count < Self.limit { data.append(part) } }
                }
                done.signal()
            }
        }

        func text(within seconds: TimeInterval) -> String {
            _ = done.wait(timeout: .now() + seconds)
            return lock.withLock { String(decoding: data, as: UTF8.self) }
        }
    }
}
#endif
