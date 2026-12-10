import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - Socket seam

/// How one machine socket ended, as the listener acts on it.
struct RelaySocketClose: Error, Equatable, Sendable {
    /// The WebSocket close code (1006 when the connection dropped without one).
    let code: Int
    let reason: String
    /// The upgrade itself was refused with HTTP 401: the token is unknown.
    let unauthorized: Bool

    /// The gateway's close codes.
    static let policy = 1008
    static let timeout = 4000
    static let revoked = 4001
    static let replaced = 4002
    static let upgrade = 4003

    static func dropped(_ reason: String = "") -> RelaySocketClose {
        RelaySocketClose(code: 1006, reason: reason, unauthorized: false)
    }
}

/// One open machine socket: text frames in and out. `receive` throws a
/// `RelaySocketClose` when the socket ends.
protocol RelaySocket: Sendable {
    func send(_ text: String) async throws
    func receive() async throws -> String
    func close(code: Int, reason: String) async
}

/// Opens machine sockets (tests use `FakeRelayGateway`).
protocol RelaySocketConnecting: Sendable {
    /// Opens `url` with the machine token as a Bearer header on the upgrade.
    func connect(url: URL, token: String) async throws -> any RelaySocket
}

// MARK: - URLSession implementation

/// The production socket: `URLSessionWebSocketTask`, no extra dependency.
struct URLSessionRelaySocketConnector: RelaySocketConnecting {
    let session: URLSession

    init(session: URLSession = URLSession(configuration: .default)) {
        self.session = session
    }

    func connect(url: URL, token: String) async throws -> any RelaySocket {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(ForgeHTTP.userAgent, forHTTPHeaderField: "User-Agent")
        let task = session.webSocketTask(with: request)
        task.resume()
        let socket = URLSessionRelaySocket(task: task)
        // The task opens lazily: a ping proves the upgrade went through, and a refused one surfaces here.
        try await socket.ping()
        return socket
    }
}

/// A `URLSessionWebSocketTask` as a `RelaySocket`.
final class URLSessionRelaySocket: RelaySocket, @unchecked Sendable {
    // `URLSessionWebSocketTask` is thread-safe; the class only forwards to it.
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) {
        self.task = task
    }

    func ping() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            task.sendPing { error in
                if let error {
                    continuation.resume(throwing: self.closeReason(error))
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func send(_ text: String) async throws {
        do { try await task.send(.string(text)) } catch { throw closeReason(error) }
    }

    func receive() async throws -> String {
        while true {
            let message: URLSessionWebSocketTask.Message
            do { message = try await task.receive() } catch { throw closeReason(error) }
            switch message {
            case .string(let text): return text
            case .data(let data): return String(decoding: data, as: UTF8.self)
            @unknown default: continue
            }
        }
    }

    func close(code: Int, reason: String) async {
        task.cancel(
            with: URLSessionWebSocketTask.CloseCode(rawValue: code) ?? .normalClosure, reason: Data(reason.utf8))
    }

    /// The close the task saw, or a 401 refused upgrade, or a dropped connection.
    private func closeReason(_ error: Error) -> RelaySocketClose {
        if let http = task.response as? HTTPURLResponse, http.statusCode == 401 {
            return RelaySocketClose(code: 1006, reason: "", unauthorized: true)
        }
        let code = task.closeCode.rawValue
        if code != 0 {
            let reason = task.closeReason.map { String(decoding: $0, as: UTF8.self) } ?? ""
            return RelaySocketClose(code: code, reason: reason, unauthorized: false)
        }
        return .dropped(error.localizedDescription)
    }
}
