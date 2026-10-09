import Foundation
import Synchronization

/// Intercepts URLSession traffic in tests. Suites using it must be `.serialized`.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    static let handler = Mutex<Handler?>(nil)
    static let requests = Mutex<[URLRequest]>([])
    static var lastRequest: URLRequest? { requests.withLock { $0.last } }

    static func reset() {
        handler.withLock { $0 = nil }
        requests.withLock { $0 = [] }
    }

    static func respond(status: Int, body: String) {
        respond(sequence: [(status, body)])
    }

    /// Replies in order; the last reply repeats once the sequence is used up.
    static func respond(sequence: [(status: Int, body: String)]) {
        let queue = ReplyQueue(sequence)
        handler.withLock {
            $0 = { request in
                let (status, body) = queue.next()
                return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
        }
    }

    static func fail(with error: URLError) {
        handler.withLock { $0 = { _ in throw error } }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.withLock { $0.append(request) }
        guard let handler = Self.handler.withLock({ $0 }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

/// Scripted replies shared with the `@Sendable` handler (a `Mutex` cannot be captured directly).
private final class ReplyQueue: Sendable {
    private let replies: Mutex<[(status: Int, body: String)]>

    init(_ replies: [(status: Int, body: String)]) {
        self.replies = Mutex(replies)
    }

    func next() -> (status: Int, body: String) {
        replies.withLock { queue in queue.count > 1 ? queue.removeFirst() : queue[0] }
    }
}
