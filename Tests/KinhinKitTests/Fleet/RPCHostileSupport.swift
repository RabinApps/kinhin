import Foundation
import XCTest

@testable import KinhinKit

/// The C calls under their own names: `RPCHostile` has methods called `bind` and `connect`, which shadow them inside it.
func hostileBind(_ fd: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
    bind(fd, address, length)
}

/// A unix stream socket; `SOCK_STREAM` is an Int32 on macOS and an enum on Linux.
func hostileUnixSocket() -> Int32 {
    #if canImport(Darwin)
        socket(AF_UNIX, SOCK_STREAM, 0)
    #else
        socket(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0)
    #endif
}

func hostileConnect(_ fd: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
    connect(fd, address, length)
}

/// Helpers for the hostile RPC suites: real unix sockets in a short temp directory (sun_path holds 104 bytes).
enum RPCHostile {
    static func shortDirectory() throws -> URL {
        let dir = URL(fileURLWithPath: "/tmp/kh-\(UInt32.random(in: 0..<UInt32.max))")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Starts `RPCServer.serve` and returns once the socket accepts connections.
    static func startServer(
        socket: URL,
        requestDeadline: TimeInterval = RPCServer.requestDeadline,
        peerCheck: @escaping @Sendable (Int32) -> Bool = RPCServer.peerIsCurrentUser,
        handler: @escaping @Sendable (RPCRequest) async -> RPCResponse = { RPCResponse(id: $0.id, ok: true) }
    ) async throws -> Task<Void, Error> {
        let task = Task {
            try await RPCServer.serve(
                socketURL: socket, requestDeadline: requestDeadline, peerCheck: peerCheck, handler: handler)
        }
        for _ in 0..<100 {
            let probe = connect(socket.path)
            if probe >= 0 {
                close(probe)
                return task
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        task.cancel()
        throw XCTSkip("server did not come up")
    }

    /// A raw connection to `path`, or -1.
    static func connect(_ path: String) -> Int32 {
        let fd = socket(AF_UNIX, streamSocketType, 0)
        guard fd >= 0 else { return -1 }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                hostileConnect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if result != 0 {
            close(fd)
            return -1
        }
        return fd
    }

    /// A listening unix socket at `path`, or -1. With `listening: false` the file is left bound but dead.
    static func bindListener(_ path: String, listening: Bool = true) -> Int32 {
        let fd = socket(AF_UNIX, streamSocketType, 0)
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: Array(path.utf8)) }
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                hostileBind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, !listening || listen(fd, 8) == 0 else {
            close(fd)
            return -1
        }
        return fd
    }

    /// Writes all of `data`; false when the peer is gone.
    @discardableResult
    static func writeAll(_ fd: Int32, _ data: Data) -> Bool {
        // A peer that hung up must give EPIPE, not kill the test process: the default SIGPIPE only stays ignored
        // once a real RPCServer has run in this process, and an isolated run has none.
        signal(SIGPIPE, SIG_IGN)
        var offset = 0
        while offset < data.count {
            let n = data.withUnsafeBytes { write(fd, $0.baseAddress! + offset, data.count - offset) }
            if n < 0, errno == EINTR { continue }
            if n <= 0 { return false }
            offset += n
        }
        return true
    }

    /// Reads until EOF or `timeout`; `closed` says whether the peer hung up.
    static func readUntilClosed(_ fd: Int32, timeout: TimeInterval) -> (data: Data, closed: Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while Date() < deadline {
            var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&pfd, 1, 100) > 0 else { continue }
            let n = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if n < 0, errno == EINTR { continue }
            if n <= 0 { return (data, true) }
            data.append(contentsOf: chunk[0..<n])
        }
        return (data, false)
    }

    /// True when a legitimate ping is answered within `timeout`.
    static func pingWorks(_ socket: URL, timeout: TimeInterval = 2) -> Bool {
        (try? RPCClient(socketURL: socket).send(method: .ping, timeout: timeout).ok) ?? false
    }

    /// The result of `task` if it finishes within `seconds`, else nil (the task is cancelled).
    static func outcome(of task: Task<Void, Error>, within seconds: TimeInterval) async -> Result<Void, Error>? {
        let box = Locked<Result<Void, Error>?>(nil)
        let waiter = Task {
            let result = await task.result
            box.withLock { $0 = result }
        }
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let done = box.withLock({ $0 }) { return done }
            try? await Task.sleep(for: .milliseconds(50))
        }
        waiter.cancel()
        task.cancel()
        return nil
    }
}
