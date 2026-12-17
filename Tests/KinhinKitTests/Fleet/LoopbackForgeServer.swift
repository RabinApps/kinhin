import Foundation
import Synchronization

@testable import KinhinKit

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Serves a forge fake's `handle(_:)` over real HTTP on 127.0.0.1, so a test can attach an account the way the engine
/// does: the descriptor builds the client itself, and no stubbed session reaches it. One request per connection.
final class LoopbackForgeServer: Sendable {
    let port: UInt16
    private let descriptor: Int32
    private let stopped = Mutex(false)
    private let handler: StubbedHandler

    typealias StubbedHandler = @Sendable (URLRequest) -> (Int, Data, [String: String])

    var instance: String { "http://127.0.0.1:\(port)" }

    init(handler: @escaping StubbedHandler) throws {
        #if canImport(Darwin)
            let stream = SOCK_STREAM
        #else
            let stream = Int32(SOCK_STREAM.rawValue)
        #endif
        let fd = socket(AF_INET, stream, 0)
        guard fd >= 0 else { throw POSIXError(.EADDRNOTAVAIL) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, length) == 0 && listen(fd, 64) == 0 && getsockname(fd, $0, &length) == 0
            }
        }
        guard bound else {
            close(fd)
            throw POSIXError(.EADDRNOTAVAIL)
        }
        descriptor = fd
        port = UInt16(bigEndian: address.sin_port)
        self.handler = handler
        Thread { [self] in serve() }.start()
    }

    /// Ends the accept loop, which closes the socket.
    func stop() { stopped.withLock { $0 = true } }

    private func serve() {
        defer { close(descriptor) }
        while !stopped.withLock({ $0 }) {
            var waiting = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            guard poll(&waiting, 1, 50) > 0 else { continue }
            let connection = accept(descriptor, nil, nil)
            guard connection >= 0 else { continue }
            answer(connection)
            close(connection)
        }
    }

    private func answer(_ connection: Int32) {
        // A client that hung up must fail the write, not end the test process with SIGPIPE.
        #if canImport(Darwin)
            var on: Int32 = 1
            setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            let flags: Int32 = 0
        #else
            let flags = Int32(MSG_NOSIGNAL)
        #endif
        guard let request = readRequest(connection) else { return }
        let (status, body, headers) = handler(request)
        var head = "HTTP/1.1 \(status) Status\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
        for (name, value) in headers { head += "\(name): \(value)\r\n" }
        var reply = Data((head + "\r\n").utf8)
        reply.append(body)
        let bytes = [UInt8](reply)
        var sent = 0
        while sent < bytes.count {
            let count = bytes[sent...].withUnsafeBytes { send(connection, $0.baseAddress, $0.count, flags) }
            guard count > 0 else { return }
            sent += count
        }
    }

    private func readRequest(_ connection: Int32) -> URLRequest? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        func readMore() -> Bool {
            let count = read(connection, &buffer, buffer.count)
            guard count > 0 else { return false }
            data.append(buffer, count: count)
            return true
        }
        let separator = Data("\r\n\r\n".utf8)
        while data.range(of: separator) == nil { guard readMore() else { return nil } }
        guard let end = data.range(of: separator) else { return nil }
        let lines = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let start = (lines.first ?? "").split(separator: " ")
        guard start.count >= 2, let url = URL(string: instance + start[1]) else { return nil }
        let length =
            lines.first { $0.lowercased().hasPrefix("content-length:") }
            .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
        while data.count - end.upperBound < length { guard readMore() else { return nil } }
        var request = URLRequest(url: url)
        request.httpMethod = String(start[0])
        if length > 0 { request.httpBody = Data(data[end.upperBound...]) }
        return request
    }
}
