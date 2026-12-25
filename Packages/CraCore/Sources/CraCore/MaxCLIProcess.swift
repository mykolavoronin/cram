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

    /// Runs a tool that prints as it goes (MaxChat). `line` gets each line at once and may write back; it ends the tool by
    /// saying it is finished or by throwing. `quiet`: how long the tool may print nothing.
    static func stream(_ executable: String, _ invocation: MaxCLIInvocation, directories: [String], quiet: TimeInterval,
                       home: String = NSHomeDirectory(), line: @escaping @Sendable (String) throws -> MaxCLIStep) async throws -> Result {
        let child = Child()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                Thread.detachNewThread {
                    continuation.resume(with: Swift.Result { try streamNow(executable, invocation, directories, quiet, home, child, line) })
                }
            }
        } onCancel: { child.stop(.cancelled) }
    }

    private static func streamNow(_ executable: String, _ invocation: MaxCLIInvocation, _ directories: [String], _ quiet: TimeInterval,
                                  _ home: String, _ child: Child, _ line: (String) throws -> MaxCLIStep) throws -> Result {
        let folder = try makeFolder(invocation)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (process, input, output, errors) = try prepare(executable, invocation, directories, home, folder)
        let ended = ProcessExit(process)
        try child.start(process)
        let err = Reader(errors.fileHandleForReading), writer = Writer(input.fileHandleForWriting)
        writer.write(invocation.input)
        if !invocation.keepsInputOpen { writer.close() }

        var thrown: Error?, rest = Data(), tail = "", heard = Date(), isFinished = false
        let descriptor = output.fileHandleForReading.fileDescriptor
        var buffer = [UInt8](repeating: 0, count: 65536)
        func take(_ text: String) throws {
            guard !text.isEmpty, !isFinished else { return }
            tail = String((tail + text + "\n").suffix(4096))
            let step = try line(text)
            step.replies.forEach { writer.write($0 + "\n") }
            isFinished = step.isFinished
        }
        do {
            reading: while !isFinished {
                var ready = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
                if poll(&ready, 1, 200) <= 0 {
                    // A process the tool left behind can hold the pipe open.
                    if child.reason != nil || !process.isRunning { break }
                    if Date().timeIntervalSince(heard) > quiet { child.stop(.timedOut); break }
                    continue
                }
                let count = read(descriptor, &buffer, buffer.count)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { break reading }
                heard = Date()
                rest.append(contentsOf: buffer[0..<count])
                guard let last = rest.lastIndex(of: UInt8(ascii: "\n")) else { continue }
                let whole = rest[rest.startIndex..<last]
                rest = Data(rest[(last + 1)...])
                for part in whole.split(separator: UInt8(ascii: "\n")) { try take(String(decoding: part, as: UTF8.self)) }
            }
            if child.reason == nil { try take(String(decoding: rest, as: UTF8.self)) }
        } catch { thrown = error }

        writer.close()
        // Its last words are in: it may tidy up for a moment.
        if thrown != nil { child.stop(.done) } else {
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) { child.stop(.done) }
        }
        ended.wait()
        child.ended()
        switch child.reason {
        case .cancelled: throw CancellationError()
        case .timedOut: throw MaxCLIError.timedOut
        case .done, nil:
            if let thrown { throw thrown }
            return Result(status: isFinished ? 0 : process.terminationStatus, output: tail, errors: err.text(within: 1))
        }
    }

    private static let prefix = "cra-max-"
    private static let sweptOnce: Void = sweep(FileManager.default.temporaryDirectory)

    /// Removes the folders of a Cra that quit while a tool ran: one can hold a conversation. `cra-max-<process>-<id>`.
    static func sweep(_ temporary: URL, isRunning: (Int32) -> Bool = { kill($0, 0) == 0 || errno == EPERM }) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: temporary.path)) ?? [] where name.hasPrefix(prefix) {
            guard let process = name.dropFirst(prefix.count).split(separator: "-").first.flatMap({ Int32($0) }), !isRunning(process) else { continue }
            try? FileManager.default.removeItem(at: temporary.appendingPathComponent(name))
        }
    }

    private static func makeFolder(_ invocation: MaxCLIInvocation) throws -> URL {
        _ = sweptOnce
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return folder
    }

    private static func prepare(_ executable: String, _ invocation: MaxCLIInvocation, _ directories: [String], _ realHome: String,
                                _ folder: URL) throws -> (Process, input: Pipe, output: Pipe, errors: Pipe) {
        let files = FileManager.default
        for (name, text) in invocation.files { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
        for (name, data) in invocation.pictures { try data.write(to: folder.appendingPathComponent(name)) }
        var variables = invocation.environment
        if let home = invocation.home {
            let own = folder.appendingPathComponent("home"), real = URL(fileURLWithPath: realHome).appendingPathComponent(home.folder)
            let inside = own.appendingPathComponent(home.folder)
            try files.createDirectory(at: inside, withIntermediateDirectories: true)
            for name in home.links where files.fileExists(atPath: real.appendingPathComponent(name).path) {
                try files.createSymbolicLink(at: inside.appendingPathComponent(name), withDestinationURL: real.appendingPathComponent(name))
            }
            variables[home.variable] = home.namesFolder ? inside.path : own.path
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
        return (process, input, output, errors)
    }

    private static func runNow(_ executable: String, _ invocation: MaxCLIInvocation, _ directories: [String],
                               _ timeout: TimeInterval, _ realHome: String, _ child: Child) throws -> Result {
        let folder = try makeFolder(invocation)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (process, input, output, errors) = try prepare(executable, invocation, directories, realHome, folder)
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
        case .done, nil: return Result(status: process.terminationStatus, output: texts.0, errors: texts.1)
        }
    }

    /// The running process, which a cancelled task or the timeout stops from another thread, also before it started.
    private final class Child: @unchecked Sendable {
        enum Reason { case cancelled, timedOut, done }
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

    /// Writes to a tool in order, on a thread that may wait for it to read.
    private final class Writer: @unchecked Sendable {
        private let handle: FileHandle
        private let queue = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        /// Nil closes the pipe.
        private var parts: [Data?] = []

        init(_ handle: FileHandle) {
            self.handle = handle
            Thread.detachNewThread { [self] in
                while true {
                    queue.wait()
                    guard let part = lock.withLock({ parts.removeFirst() }) else { break }
                    try? handle.write(contentsOf: part)
                }
                try? handle.close()
            }
        }

        func write(_ text: String) { add(Data(text.utf8)) }
        /// Once is enough; a second one waits for nobody.
        func close() { add(nil) }

        private func add(_ part: Data?) {
            lock.withLock { parts.append(part) }
            queue.signal()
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
                // read(2) hands over what is there. FileHandle waits for a full buffer or the end, and the end doesn't come while
                // another process holds the pipe: an answer already printed was lost.
                var buffer = [UInt8](repeating: 0, count: 65536)
                reading: while true {
                    let count = read(handle.fileDescriptor, &buffer, buffer.count)
                    if count < 0, errno == EINTR { continue }
                    guard count > 0 else { break reading }
                    lock.withLock { if data.count < Self.limit { data.append(contentsOf: buffer[0..<count]) } }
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
