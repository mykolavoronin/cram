import Foundation

/// `MaxAPI`'s way to the providers: no cookies, no cache, nothing on disk. A redirect is refused, since the key's header
/// would go along to wherever it leads.
public final class MaxAPINetwork: NSObject, MaxAPITransport, URLSessionTaskDelegate {
    public static let shared = MaxAPINetwork()

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration)
    }()

    public func lines(for request: URLRequest) async throws -> (status: Int, lines: AsyncThrowingStream<String, Error>) {
        let (bytes, response) = try await session.bytes(for: request, delegate: self)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in bytes.lines { continuation.yield(line) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel(); bytes.task.cancel() }
        })
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest) async -> URLRequest? { nil }
}

extension MaxAPI {
    /// This device's own keys.
    public init() { self.init(keys: MaxKeychain(), transport: MaxAPINetwork.shared) }
}
