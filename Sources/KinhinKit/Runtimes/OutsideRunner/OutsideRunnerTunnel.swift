import Foundation
import Synchronization

#if canImport(Darwin)
    import Darwin

    /// The runner's only way out to the internet: an HTTPS `CONNECT` relay on a loopback port the kernel picks at
    /// random. Seatbelt on macOS 26 cannot tell this Mac's addresses from others (no `localhost` rule matches there),
    /// but it can tell ports apart, so the runner's sandbox allows TCP to this port alone and the relay decides where
    /// a connection goes: port 443 of a name whose every address is public. It resolves the name itself and connects
    /// to exactly the addresses it checked, so a name cannot change its answer in between. It never reads what it
    /// passes on, and it logs only what it refuses.
    final class OutsideRunnerTunnel: Sendable {
        typealias Resolve = @Sendable (String) throws -> [OutsideRunnerAddress]
        /// A connected socket, or nil.
        typealias Dial = @Sendable (OutsideRunnerAddress, UInt16) -> Int32?

        let port: UInt16
        private let listener: Int32
        private let vm: String
        private let resolve: Resolve
        private let dial: Dial
        private let state = Mutex(State())

        private struct State {
            var closed = false
            var listening = true
            /// Both ends of every open connection.
            var sockets: Set<Int32> = []
            var connections = 0
        }

        static let destinationPort: UInt16 = 443
        /// The runner keeps a handful open: its websocket, its REST calls and a step's uploads.
        static let maximumConnections = 64
        private static let maximumRequest = 8 * 1024
        private static let requestSeconds = 10
        private static let connectSeconds: Int32 = 10
        /// The runner's websocket pings well inside this; anything quiet for longer is gone.
        private static let idleSeconds = 30 * 60

        init(
            vm: String, resolve: @escaping Resolve = OutsideRunnerTunnel.systemResolve,
            dial: @escaping Dial = OutsideRunnerTunnel.systemDial
        ) throws {
            self.vm = vm
            self.resolve = resolve
            self.dial = dial
            let fd = socket(AF_INET, streamSocketType, 0)
            guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_addr.s_addr = in_addr_t(INADDR_LOOPBACK).bigEndian
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let bound = withUnsafeMutablePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    systemBind(fd, $0, length) == 0 && listen(fd, 32) == 0 && getsockname(fd, $0, &length) == 0
                }
            }
            guard bound else {
                let code = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                _ = systemClose(fd)
                throw code
            }
            listener = fd
            port = UInt16(bigEndian: address.sin_port)
            signal(SIGPIPE, SIG_IGN)
            Thread.detachNewThread { [self] in takeConnections() }
        }

        /// Takes no more connections and cuts the open ones.
        func close() {
            // Under the lock, so that no socket is closed, and its number reused, in between.
            state.withLock { state in
                state.closed = true
                for fd in state.sockets { _ = shutdown(fd, SHUT_RDWR) }
            }
        }

        /// True once it is closed, no longer listens and every connection has ended.
        var isFinished: Bool { state.withLock { $0.closed && !$0.listening && $0.connections == 0 } }

        private var isClosed: Bool { state.withLock { $0.closed } }

        private func takeConnections() {
            defer {
                _ = systemClose(listener)
                state.withLock { $0.listening = false }
            }
            while !isClosed {
                var ready = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
                guard poll(&ready, 1, 100) > 0 else { continue }
                let fd = accept(listener, nil, nil)
                guard fd >= 0 else { continue }
                _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
                let admitted = state.withLock { state in
                    guard !state.closed, state.connections < Self.maximumConnections else { return false }
                    state.connections += 1
                    state.sockets.insert(fd)
                    return true
                }
                guard admitted else {
                    if !isClosed { refuse(fd, "503 Service Unavailable", why: "a connection over the limit") }
                    _ = systemClose(fd)
                    continue
                }
                Thread.detachNewThread { [self] in
                    serve(fd)
                    forget(fd)
                    state.withLock { $0.connections -= 1 }
                }
            }
        }

        private func remember(_ fd: Int32) -> Bool {
            state.withLock { state in
                guard !state.closed else { return false }
                state.sockets.insert(fd)
                return true
            }
        }

        private func forget(_ fd: Int32) {
            state.withLock { _ = $0.sockets.remove(fd) }
            _ = systemClose(fd)
        }

        // MARK: - One connection

        private func serve(_ client: Int32) {
            Self.setTimeout(client, SO_RCVTIMEO, seconds: Self.requestSeconds)
            guard let (head, early) = Self.readRequest(client) else {
                // Cut by `close`, not refused.
                if isClosed { return }
                return refuse(client, "400 Bad Request", why: "a request it could not read")
            }
            let target: Target
            switch Target.parse(head) {
            case .success(let parsed): target = parsed
            case .failure(let problem): return refuse(client, problem.status, why: problem.why)
            }
            guard target.port == Self.destinationPort else {
                return refuse(client, "403 Forbidden", why: "port \(target.port) of \(target.host)")
            }
            let addresses: [OutsideRunnerAddress]
            do {
                addresses = try resolve(target.host)
            } catch {
                return refuse(client, "502 Bad Gateway", why: "\(target.host), which does not resolve")
            }
            guard !addresses.isEmpty else {
                return refuse(client, "502 Bad Gateway", why: "\(target.host), which does not resolve")
            }
            // One private answer is enough: a name that also points here is not asked again.
            if let inside = addresses.first(where: { !$0.isPublic }) {
                return refuse(client, "403 Forbidden", why: "\(target.host), which resolves to \(inside)")
            }
            // A plain loop: `lazy.compactMap(…).first` would dial the first address twice.
            var connected: Int32?
            for address in addresses where connected == nil { connected = dial(address, target.port) }
            guard let remote = connected else {
                return refuse(client, "502 Bad Gateway", why: "\(target.host), which did not answer")
            }
            guard remember(remote) else { return forget(remote) }
            defer { forget(remote) }
            Self.setTimeout(client, SO_RCVTIMEO, seconds: 0)
            for fd in [client, remote] { Self.setTimeout(fd, SO_SNDTIMEO, seconds: 60) }
            guard OutsideRunnerFrame.writeAll(Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8), to: client),
                early.isEmpty || OutsideRunnerFrame.writeAll(early, to: remote)
            else { return }
            splice(client, remote)
        }

        private func refuse(_ fd: Int32, _ status: String, why: String) {
            Log.warn(vm, "the runner's network relay refused \(why)")
            _ = OutsideRunnerFrame.writeAll(
                Data("HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8), to: fd)
        }

        /// Passes bytes both ways until both sides are done, or it is closed, or nothing moved for a long time.
        private func splice(_ client: Int32, _ remote: Int32) {
            var open = [true, true]
            var quiet = 0
            var buffer = [UInt8](repeating: 0, count: 64 * 1024)
            let ends = [client, remote]
            while open.contains(true), !isClosed, quiet < Self.idleSeconds * 1000 {
                var ready = ends.enumerated().map { index, fd in
                    pollfd(fd: open[index] ? fd : -1, events: Int16(POLLIN), revents: 0)
                }
                let count = poll(&ready, nfds_t(ready.count), 1000)
                if count < 0, errno != EINTR { return }
                guard count > 0 else {
                    quiet += 1000
                    continue
                }
                quiet = 0
                for (index, item) in ready.enumerated() where open[index] && item.revents != 0 {
                    let other = ends[1 - index]
                    let read = buffer.withUnsafeMutableBytes { systemRead(ends[index], $0.baseAddress, $0.count) }
                    if read < 0, errno == EINTR || errno == EAGAIN { continue }
                    guard read > 0 else {
                        open[index] = false
                        _ = shutdown(other, SHUT_WR)
                        continue
                    }
                    guard OutsideRunnerFrame.writeAll(Data(buffer[0..<read]), to: other) else { return }
                }
            }
        }

        // MARK: - The request

        /// The head up to its blank line, and what the client already sent after it (its TLS hello, say).
        private static func readRequest(_ fd: Int32) -> (String, Data)? {
            var received = Data()
            var chunk = [UInt8](repeating: 0, count: 1024)
            let end = Data("\r\n\r\n".utf8)
            while received.count < maximumRequest {
                let count = chunk.withUnsafeMutableBytes { systemRead(fd, $0.baseAddress, $0.count) }
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return nil }
                received.append(contentsOf: chunk[0..<count])
                if let range = received.range(of: end) {
                    guard let head = String(data: received[..<range.lowerBound], encoding: .utf8) else { return nil }
                    return (head, Data(received[range.upperBound...]))
                }
            }
            return nil
        }

        struct Target: Equatable {
            let host: String
            let port: UInt16

            struct Problem: Error, Equatable {
                let status: String
                let why: String
            }

            /// `CONNECT host:port HTTP/1.x`; the headers after it are not needed.
            static func parse(_ head: String) -> Result<Target, Problem> {
                let line = head.split(separator: "\r\n", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
                let parts = line.split(separator: " ", omittingEmptySubsequences: false)
                guard parts.count == 3, parts[2] == "HTTP/1.1" || parts[2] == "HTTP/1.0" else {
                    return .failure(Problem(status: "400 Bad Request", why: "a request it could not read"))
                }
                guard parts[0] == "CONNECT" else {
                    return .failure(Problem(status: "405 Method Not Allowed", why: "a request other than CONNECT"))
                }
                let authority = String(parts[1])
                guard let colon = authority.lastIndex(of: ":"),
                    let port = UInt16(authority[authority.index(after: colon)...])
                else { return .failure(Problem(status: "400 Bad Request", why: "a CONNECT without a port")) }
                var host = String(authority[..<colon])
                if host.hasPrefix("[") && host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
                let allowed = CharacterSet(
                    charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-:_")
                guard !host.isEmpty, host.count <= 253, host.unicodeScalars.allSatisfy(allowed.contains) else {
                    return .failure(Problem(status: "400 Bad Request", why: "a CONNECT to a malformed name"))
                }
                return .success(Target(host: host, port: port))
            }
        }

        // MARK: - The system's resolver and sockets

        static func systemResolve(_ host: String) throws -> [OutsideRunnerAddress] {
            var hints = addrinfo()
            hints.ai_family = AF_UNSPEC
            hints.ai_socktype = streamSocketType
            var list: UnsafeMutablePointer<addrinfo>?
            let status = getaddrinfo(host, nil, &hints, &list)
            guard status == 0 else {
                throw POSIXError(.EHOSTUNREACH)
            }
            defer { freeaddrinfo(list) }
            var addresses: [OutsideRunnerAddress] = []
            var entry = list
            while let current = entry?.pointee {
                if let raw = current.ai_addr {
                    switch Int32(raw.pointee.sa_family) {
                    case AF_INET:
                        raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                            addresses.append(.v4(UInt32(bigEndian: $0.pointee.sin_addr.s_addr)))
                        }
                    case AF_INET6:
                        raw.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                            addresses.append(.v6(withUnsafeBytes(of: $0.pointee.sin6_addr) { Array($0) }))
                        }
                    default:
                        // A family it cannot judge counts as private.
                        addresses.append(.v4(0))
                    }
                }
                entry = current.ai_next
            }
            return addresses
        }

        /// Connects within `connectSeconds`; nil when it cannot.
        static func systemDial(_ address: OutsideRunnerAddress, _ port: UInt16) -> Int32? {
            var storage = sockaddr_storage()
            let length: Int
            switch address {
            case .v4(let value):
                length = MemoryLayout<sockaddr_in>.size
                withUnsafeMutablePointer(to: &storage) {
                    $0.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
                        pointer.pointee.sin_len = UInt8(length)
                        pointer.pointee.sin_family = sa_family_t(AF_INET)
                        pointer.pointee.sin_port = port.bigEndian
                        pointer.pointee.sin_addr.s_addr = value.bigEndian
                    }
                }
            case .v6(let bytes):
                guard bytes.count == 16 else { return nil }
                length = MemoryLayout<sockaddr_in6>.size
                withUnsafeMutablePointer(to: &storage) {
                    $0.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { pointer in
                        pointer.pointee.sin6_len = UInt8(length)
                        pointer.pointee.sin6_family = sa_family_t(AF_INET6)
                        pointer.pointee.sin6_port = port.bigEndian
                        withUnsafeMutableBytes(of: &pointer.pointee.sin6_addr) { $0.copyBytes(from: bytes) }
                    }
                }
            }
            let fd = socket(Int32(storage.ss_family), streamSocketType, 0)
            guard fd >= 0 else { return nil }
            _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
            var on: Int32 = 1
            _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            let flags = fcntl(fd, F_GETFL)
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
            let started = withUnsafePointer(to: &storage) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(length)) }
            }
            var connected = started == 0
            if !connected, errno == EINPROGRESS {
                var ready = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                var problem: Int32 = 0
                var size = socklen_t(MemoryLayout<Int32>.size)
                connected =
                    poll(&ready, 1, connectSeconds * 1000) == 1
                    && getsockopt(fd, SOL_SOCKET, SO_ERROR, &problem, &size) == 0 && problem == 0
            }
            guard connected else {
                _ = systemClose(fd)
                return nil
            }
            _ = fcntl(fd, F_SETFL, flags)
            return fd
        }

        private static func setTimeout(_ fd: Int32, _ option: Int32, seconds: Int) {
            var limit = timeval(tv_sec: seconds, tv_usec: 0)
            _ = setsockopt(fd, SOL_SOCKET, option, &limit, socklen_t(MemoryLayout<timeval>.size))
        }
    }
#endif
