import AppKit

/// The command bar's search for files: asks the program inside Twofold (CraCore FileSearch) and hands over what it has
/// found so far, each time it finds more. One search at a time; the next one, or `cancel`, ends the one before.
@MainActor
final class FileFinder {
    /// Typing pauses this long before a search starts, so a word doesn't start one for each letter.
    private static let pause = Duration.milliseconds(120)
    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        task = nil
    }

    func find(_ query: String, limit: Int, found: @escaping @MainActor ([FileSearch.File]) -> Void) {
        cancel()
        guard let request = FileSearch.request(query, limit: limit), let helper = FileShower.searchHelper else { return }
        task = Task { @MainActor in
            try? await Task.sleep(for: Self.pause)
            guard !Task.isCancelled else { return }
            for await answer in Self.answers(from: helper, to: request) {
                guard !Task.isCancelled else { return }
                switch answer {
                case .files(let files): found(files)
                case .failed(let why):
                    // Twofold's words, never what was searched.
                    CraLog.note("file search failed: \(why)")
                    found([])
                case .done: return
                }
            }
        }
    }

    /// The helper's answers as they come. It ends with its last answer, or when nobody listens any more.
    private nonisolated static func answers(from helper: URL, to request: Data) -> AsyncStream<FileSearch.Answer> {
        AsyncStream { continuation in
            let process = Process()
            let input = Pipe(), output = Pipe()
            process.executableURL = helper
            process.arguments = ["--local"]
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            // A helper that ended before it read the request must not end Cra.
            _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            do {
                try process.run()
                try input.fileHandleForWriting.write(contentsOf: request)
                try input.fileHandleForWriting.close()
            } catch {
                if process.isRunning { process.terminate() }
                continuation.yield(.failed(error.localizedDescription))
                continuation.finish()
                return
            }
            continuation.onTermination = { _ in if process.isRunning { process.terminate() } }
            Thread.detachNewThread {
                var lines = MCPLines()
                reading: while true {
                    let data = output.fileHandleForReading.availableData
                    guard !data.isEmpty else { break }
                    for case .line(let line) in lines.feed(data) {
                        guard let answer = FileSearch.answer(line) else { continue }
                        continuation.yield(answer)
                        if case .files = answer { continue }
                        break reading
                    }
                }
                continuation.finish()
            }
        }
    }
}
