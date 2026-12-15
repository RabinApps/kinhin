import Foundation
import Synchronization

@testable import KinhinKit

/// A Kinhin Relay gateway in memory: stands in for the machine socket
/// (`URLSessionRelaySocketConnector`) so `RelayListener` can be driven without
/// a network. Tests send gateway frames (raw, or as Connect stream items and
/// Exits), close the socket with a code, refuse tokens, and read every frame
/// the machine sent. Pinned to the real frames by `FakeRelayGatewayContractTests`.
final class FakeRelayGateway: RelaySocketConnecting, Sendable {
    private struct State {
        var socket: FakeRelaySocket?
        var connections: [(url: URL, token: String)] = []
        var sent: [String] = []
        var refusedTokens: Set<String> = []
        /// Close codes handed to the next connects instead of opening (e.g. 4002).
        var refuseNext: [RelaySocketClose] = []
    }

    private let state = Mutex(State())

    init() {}

    // MARK: - RelaySocketConnecting

    func connect(url: URL, token: String) async throws -> any RelaySocket {
        let socket = FakeRelaySocket(gateway: self)
        try state.withLock { state in
            state.connections.append((url, token))
            if state.refusedTokens.contains(token) {
                throw RelaySocketClose(code: 1006, reason: "", unauthorized: true)
            }
            if !state.refuseNext.isEmpty { throw state.refuseNext.removeFirst() }
            state.socket = socket
        }
        return socket
    }

    fileprivate func record(_ text: String) {
        state.withLock { $0.sent.append(text) }
    }

    // MARK: - Driving it

    /// Refuses the upgrade for `token` with HTTP 401.
    func refuse(token: String) { state.withLock { _ = $0.refusedTokens.insert(token) } }

    /// The next connect fails with `close` instead of opening.
    func refuseNextConnect(with close: RelaySocketClose) { state.withLock { $0.refuseNext.append(close) } }

    /// Sends one gateway frame.
    func push(_ frame: [String: Any]) {
        // Test frames are literal dictionaries of JSON types.
        let data = (try? JSONSerialization.data(withJSONObject: frame, options: [.sortedKeys])) ?? Data()
        pushRaw(String(decoding: data, as: UTF8.self))
    }

    /// Sends Connect stream items (each a `type`d object) as one Chunk on the latest Connect request.
    func stream(_ items: [[String: Any]]) {
        guard let id = requests(tag: "Connect").last?.id else { return }
        push(["_tag": "Chunk", "requestId": id, "values": items])
    }

    /// Ends request `id`: Success, or Failure with a ProtocolError.
    func exit(_ id: String, failure: (code: String, message: String)? = nil) {
        let exit: [String: Any] =
            failure.map {
                [
                    "_tag": "Failure",
                    "cause": [
                        ["_tag": "Fail", "error": ["_tag": "ProtocolError", "code": $0.code, "message": $0.message]]
                    ],
                ]
            } ?? ["_tag": "Success"]
        push(["_tag": "Exit", "requestId": id, "exit": exit])
    }

    func pushRaw(_ text: String) {
        state.withLock { $0.socket }?.deliver(text)
    }

    /// Closes the open socket from the gateway's side with `code`.
    func close(code: Int, reason: String = "") {
        let socket = state.withLock { state -> FakeRelaySocket? in
            defer { state.socket = nil }
            return state.socket
        }
        socket?.end(RelaySocketClose(code: code, reason: reason, unauthorized: false))
    }

    // MARK: - Reading it

    var connections: [(url: URL, token: String)] { state.withLock { $0.connections } }
    var isOpen: Bool { state.withLock { $0.socket != nil } }

    /// Every frame the machine sent, decoded.
    var sent: [[String: Any]] {
        state.withLock { $0.sent }.compactMap {
            (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any]
        }
    }

    var sentText: [String] { state.withLock { $0.sent } }

    /// The machine's Requests for `tag`, oldest first: id and payload.
    func requests(tag: String) -> [(id: String, payload: [String: Any])] {
        sent.compactMap { frame in
            guard frame["_tag"] as? String == "Request", frame["tag"] as? String == tag, let id = frame["id"] as? String
            else { return nil }
            return (id, frame["payload"] as? [String: Any] ?? [:])
        }
    }

    /// The payloads of the machine's Requests for `tag`.
    func payloads(_ tag: String) -> [[String: Any]] { requests(tag: tag).map(\.payload) }

    /// The machine's frames with envelope tag `tag` (Ack, Ping…).
    func frames(_ tag: String) -> [[String: Any]] { sent.filter { $0["_tag"] as? String == tag } }

    /// Waits until `condition` holds (or fails after `timeout`).
    func waitUntil(
        timeout: Duration = .seconds(5), _ what: String = "condition",
        _ condition: @Sendable (FakeRelayGateway) -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition(self) {
            guard ContinuousClock.now < deadline else {
                throw NSError(
                    domain: "FakeRelayGateway", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "timed out waiting for \(what); sent: \(sentText)"])
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

/// One fake machine socket: frames the gateway pushes come out of `receive`.
final class FakeRelaySocket: RelaySocket, Sendable {
    private struct State {
        var inbox: [String] = []
        var closed: RelaySocketClose?
        var waiter: CheckedContinuation<String, Error>?
    }

    private let state = Mutex(State())
    private let gateway: FakeRelayGateway

    fileprivate init(gateway: FakeRelayGateway) {
        self.gateway = gateway
    }

    func send(_ text: String) async throws {
        if let closed = state.withLock({ $0.closed }) { throw closed }
        gateway.record(text)
    }

    func receive() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            state.withLock { state in
                if !state.inbox.isEmpty {
                    continuation.resume(returning: state.inbox.removeFirst())
                } else if let closed = state.closed {
                    continuation.resume(throwing: closed)
                } else {
                    state.waiter = continuation
                }
            }
        }
    }

    func close(code: Int, reason: String) async {
        end(RelaySocketClose(code: code, reason: reason, unauthorized: false))
    }

    fileprivate func deliver(_ text: String) {
        state.withLock { state in
            if let waiter = state.waiter {
                state.waiter = nil
                waiter.resume(returning: text)
            } else {
                state.inbox.append(text)
            }
        }
    }

    fileprivate func end(_ close: RelaySocketClose) {
        state.withLock { state in
            guard state.closed == nil else { return }
            state.closed = close
            if let waiter = state.waiter {
                state.waiter = nil
                waiter.resume(throwing: close)
            }
        }
    }
}
