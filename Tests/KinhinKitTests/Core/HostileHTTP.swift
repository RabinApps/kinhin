import Foundation
import Synchronization

@testable import KinhinKit

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A scripted network for the hostile-HTTP suites: answers every request from `script`, turns a 3xx with a `Location`
/// into a real URLProtocol redirect (so the session's delegate decides whether it is followed, exactly as it does for
/// a real server), copies every request header onto the redirect (the worst case: a forge's custom token header is not
/// stripped), records every request that reaches the "network", and can stream a body that never ends.
final class HostileProtocol: URLProtocol, @unchecked Sendable {
    enum Reply: Sendable {
        case respond(status: Int, headers: [String: String] = [:], body: Data = Data())
        /// `chunk` over and over, up to `hardStop` bytes, unless the client cancels first. A `URLProtocol` gets no
        /// backpressure, so only the first `burst` bytes (set it just past the reader's cap) are sent at full speed;
        /// the rest trickle, so that a slow reader (a sanitizer build, a busy Mac) is not buried before it cancels.
        case endless(chunk: Data, hardStop: Int, burst: Int = 1_310_720, headers: [String: String] = [:])
    }

    typealias Script = @Sendable (URLRequest) -> Reply

    private struct State {
        var script: Script?
        var requests: [URLRequest] = []
        var bytesSent = 0
        var finishedNormally = false
        var cancelledEarly = false
    }

    private static let state = Mutex(State())
    private let cancelled = Locked(false)
    private let streaming = Locked(false)

    static func install(_ script: @escaping Script) {
        state.withLock { $0 = State(script: script) }
    }

    static func reset() { state.withLock { $0 = State() } }

    /// Every request that reached the stubbed network, in order.
    static var requests: [URLRequest] { state.withLock { $0.requests } }
    static var bytesSent: Int { state.withLock { $0.bytesSent } }
    /// True once an `.endless` reply ran to its hard stop (nobody cut it off).
    static var endlessRanToTheEnd: Bool { state.withLock { $0.finishedNormally } }
    /// True once the client stopped an `.endless` reply before its hard stop. It does so some time after the caller's
    /// error, so wait for it.
    static var endlessWasCancelled: Bool { state.withLock { $0.cancelledEarly } }

    /// A session whose only transport is this protocol.
    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [HostileProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let reply = Self.state.withLock { state -> Reply? in
            state.requests.append(request)
            return state.script?(request)
        }
        guard let reply, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        switch reply {
        case .respond(let status, let headers, let body):
            let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            if (300...308).contains(status), let location = headers["Location"], let target = URL(string: location) {
                var next = URLRequest(url: target)
                next.httpMethod = (status == 307 || status == 308) ? request.httpMethod : "GET"
                next.allHTTPHeaderFields = request.allHTTPHeaderFields
                #if !canImport(FoundationNetworking)
                    // swift-corelibs-foundation traps on a protocol-reported redirect, so Linux gets the 3xx as is.
                    client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
                #endif
                // A session that refuses the redirect carries on with this 3xx as the answer; one that follows
                // it stops this load first, so the rest is ignored.
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case .endless(let chunk, let hardStop, let burst, let headers):
            streaming.withLock { $0 = true }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            let stop = cancelled
            let weakSelf = WeakProtocol(self)  // the thread closure is @Sendable, this instance is not
            Thread.detachNewThread {
                var sent = 0
                while sent < hardStop, !stop.withLock({ $0 }) {
                    guard let proto = weakSelf.value else { return }
                    proto.client?.urlProtocol(proto, didLoad: chunk)
                    sent += chunk.count
                    Self.state.withLock { $0.bytesSent += chunk.count }
                    usleep(sent < burst ? 200 : 20_000)
                }
                guard let proto = weakSelf.value, !stop.withLock({ $0 }) else { return }
                Self.state.withLock { $0.finishedNormally = true }
                proto.client?.urlProtocolDidFinishLoading(proto)
            }
        }
    }

    override func stopLoading() {
        cancelled.withLock { $0 = true }
        guard streaming.withLock({ $0 }) else { return }
        Self.state.withLock { if !$0.finishedNormally { $0.cancelledEarly = true } }
    }
}

/// A weak reference that may cross into a `@Sendable` closure; the protocol is only touched through its `client`.
private final class WeakProtocol: @unchecked Sendable {
    weak var value: HostileProtocol?
    init(_ value: HostileProtocol) { self.value = value }
}

extension URLRequest {
    /// The header value regardless of case, for asserting a credential did or did not travel.
    func sentHeader(_ name: String) -> String? { value(forHTTPHeaderField: name) }
}
