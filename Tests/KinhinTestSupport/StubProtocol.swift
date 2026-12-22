import Foundation
import Synchronization

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Intercepts URLSession traffic for deterministic tests.
final class StubProtocol: URLProtocol {
    /// The stubbed HTTP behavior: status, body, headers. Read from CFNetwork
    /// loader threads (URLProtocol hands requests to its own queue), written
    /// from test code (`setup`/`defer`) — so the storage is mutex-guarded:
    /// ThreadSanitizer would otherwise flag every test that swaps handlers.
    private static let handlerBox = Mutex<Stored?>(nil)

    /// Wraps the closure: kept bare in the generic `Mutex`, every access could add a layer of thunks to it, and a
    /// handler asked a few thousand times overflowed the loader thread's stack.
    private struct Stored: Sendable { let handler: StubHandler }

    /// Set from test code; invoked on CFNetwork loader threads. Handlers must
    /// be `@Sendable` (and therefore only capture Sendable state).
    static var handler: StubHandler? {
        get { handlerBox.withLock { $0 }?.handler }
        set {
            let stored = newValue.map(Stored.init)
            handlerBox.withLock { $0 = stored }
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let (status, data, headers) = handler(request)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
        answered.withLock { $0 = true }
    }

    /// Set once the stub has answered, which it does before `startLoading` returns.
    private let answered = Mutex(false)

    override func stopLoading() {
        // On Linux, `URLSessionTask.cancel()` calls this and then the client's `didFailWithError`, even for a task that
        // has already finished and left its session: that call ended the test process, or left a request waiting for
        // good. A stub that has answered drops its client, so the late failure goes nowhere; one that has not keeps it,
        // and the cancel still ends the request.
        #if canImport(FoundationNetworking)
            if answered.withLock({ $0 }) { client = nil }
        #endif
    }
}

/// The handler signature `StubProtocol.handler` accepts. Marked `@Sendable`
/// because CFNetwork invokes it off the test's thread.
typealias StubHandler = @Sendable (URLRequest) -> (Int, Data, [String: String])
