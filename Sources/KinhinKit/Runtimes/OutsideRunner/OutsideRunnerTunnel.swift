import Foundation
import Synchronization

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// The runner's only way out to the internet: an HTTPS `CONNECT` relay on a loopback port the kernel picks at
/// random. Seatbelt on macOS 26 cannot tell this Mac's addresses from others (no `localhost` rule matches there),
/// but it can tell ports apart, so the runner's sandbox allows TCP to this port alone and the relay decides where
/// a connection goes: port 443 of a name whose every address is public. It resolves the name itself and connects
/// to exactly the addresses it checked, so a name cannot change its answer in between. It never reads what it
/// passes on, and it logs only what it refuses.
///
/// On Linux the runner's sandbox has a network of its own with nothing in it, so the relay also listens on a unix
/// socket, which a path reaches from any network: `socat` in the sandbox passes its loopback port on to it. A
/// connection there is served like one on the port.
final class OutsideRunnerTunnel: Sendable {
    typealias Resolve = @Sendable (String) throws -> [OutsideRunnerAddress]
    /// A connected socket, or nil.
    typealias Dial = @Sendable (OutsideRunnerAddress, UInt16) -> Int32?

    let port: UInt16
    /// The unix socket it also listens on, if it was given one.
    let unixSocket: URL?
    private let listeners: [Int32]
    /// The unix socket's file as it was made, so that only that one is removed at the end.
    private let unixSocketFile: FileIdentity?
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

    private struct FileIdentity: Equatable {
        let device: UInt64
        let inode: UInt64

        init(_ info: stat) {
            device = UInt64(truncatingIfNeeded: info.st_dev)
            inode = UInt64(truncatingIfNeeded: info.st_ino)
        }
    }

    static let destinationPort: UInt16 = 443
    /// The runner keeps a handful open: its websocket, its REST calls and a step's uploads.
    static let maximumConnections = 64
    private static let maximumRequest = 8 * 1024
    private static let requestSeconds = 10
    static let connectSeconds: Int32 = 10
    /// The runner's websocket pings well inside this; anything quiet for longer is gone.
    private static let idleSeconds = 30 * 60
    private static let loopback: UInt32 = 0x7f00_0001

    /// `unixSocket` is made owner-only, in a folder only its owner may enter. A socket left there by an earlier
    /// relay is replaced; any other file in its place is refused.
    init(
        vm: String, unixSocket: URL? = nil, resolve: @escaping Resolve = OutsideRunnerTunnel.systemResolve,
        dial: @escaping Dial = OutsideRunnerTunnel.systemDial
    ) throws {
        self.vm = vm
        self.unixSocket = unixSocket
        self.resolve = resolve
        self.dial = dial
        let (tcp, port) = try Self.listenOnLoopback()
        self.port = port
        if let unixSocket {
            do {
                let (fd, file) = try Self.listenOnUnixSocket(at: unixSocket, vm: vm)
                listeners = [tcp, fd]
                unixSocketFile = file
            } catch {
                _ = systemClose(tcp)
                throw error
            }
        } else {
            listeners = [tcp]
            unixSocketFile = nil
        }
        signal(SIGPIPE, SIG_IGN)
        Thread.detachNewThread { [self] in takeConnections() }
    }

    /// Takes no more connections and cuts the open ones.
    func close() {
        // Under the lock, so that no socket is closed, and its number reused, in between.
        state.withLock { state in
            state.closed = true
            for fd in state.sockets { _ = shutdown(fd, Int32(SHUT_RDWR)) }
        }
    }

    /// True once it is closed, no longer listens and every connection has ended.
    var isFinished: Bool { state.withLock { $0.closed && !$0.listening && $0.connections == 0 } }

    private var isClosed: Bool { state.withLock { $0.closed } }

    private func takeConnections() {
        defer {
            for listener in listeners { _ = systemClose(listener) }
            removeUnixSocket()
            state.withLock { $0.listening = false }
        }
        while !isClosed {
            var ready = listeners.map { pollfd(fd: $0, events: Int16(POLLIN), revents: 0) }
            guard poll(&ready, nfds_t(ready.count), 100) > 0 else { continue }
            for (index, item) in ready.enumerated() where item.revents != 0 {
                let fd = accept(item.fd, nil, nil)
                guard fd >= 0 else { continue }
                _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
                // The socket's folder keeps others out already; this is in case its mode is ever changed.
                guard index == 0 || peerRunsAsCurrentUser(fd) else {
                    _ = systemClose(fd)
                    continue
                }
                admit(fd)
            }
        }
    }

    private func admit(_ fd: Int32) {
        let admitted = state.withLock { state in
            guard !state.closed, state.connections < Self.maximumConnections else { return false }
            state.connections += 1
            state.sockets.insert(fd)
            return true
        }
        guard admitted else {
            if !isClosed { refuse(fd, "503 Service Unavailable", why: "a connection over the limit") }
            _ = systemClose(fd)
            return
        }
        Thread.detachNewThread { [self] in
            serve(fd)
            forget(fd)
            state.withLock { $0.connections -= 1 }
        }
    }

    // MARK: - Listening

    /// A socket on a loopback port the kernel picks, and that port.
    private static func listenOnLoopback() throws -> (Int32, UInt16) {
        let fd = socket(AF_INET, streamSocketType, 0)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var address = sockaddr_in()
        #if canImport(Darwin)
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = loopback.bigEndian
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
        return (fd, UInt16(bigEndian: address.sin_port))
    }

    /// A unix socket at `path`, 0600 in a 0700 folder, and its file.
    private static func listenOnUnixSocket(at path: URL, vm: String) throws -> (Int32, FileIdentity) {
        try preparePrivateFolder(path.deletingLastPathComponent(), vm: vm)
        var info = stat()
        if lstat(path.path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == geteuid() else {
                throw TartError.outsideRunnerUnavailable(
                    vm: vm, reason: "\(path.path) is in the way of its network relay's socket")
            }
            // An earlier relay's, of a helper that was killed: the caller holds the instance's lock.
            guard unlink(path.path) == 0 || errno == ENOENT else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } else if errno != ENOENT {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let fd = try OutsideRunnerFrame.withAddress(path.path, systemBind)
        guard chmod(path.path, 0o600) == 0, listen(fd, 32) == 0, lstat(path.path, &info) == 0 else {
            let code = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            _ = systemClose(fd)
            unlink(path.path)
            throw code
        }
        return (fd, FileIdentity(info))
    }

    /// Makes `folder` if it is missing, and refuses it unless it is a real folder of this user's; then only they may
    /// enter it. The mode is set through a descriptor opened without following links, so it cannot land elsewhere.
    private static func preparePrivateFolder(_ folder: URL, vm: String) throws {
        if mkdir(folder.path, 0o700) != 0, errno != EEXIST {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let fd = systemOpen(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        var info = stat()
        guard fd >= 0, fstat(fd, &info) == 0, info.st_uid == geteuid(), fchmod(fd, 0o700) == 0 else {
            if fd >= 0 { _ = systemClose(fd) }
            throw TartError.outsideRunnerUnavailable(
                vm: vm, reason: "\(folder.path) is no private folder for its network relay's socket")
        }
        _ = systemClose(fd)
    }

    /// Unless another file has taken its place since.
    private func removeUnixSocket() {
        guard let unixSocket, let unixSocketFile else { return }
        var info = stat()
        guard lstat(unixSocket.path, &info) == 0, FileIdentity(info) == unixSocketFile else { return }
        unlink(unixSocket.path)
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
                    _ = shutdown(other, Int32(SHUT_WR))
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

    private static func setTimeout(_ fd: Int32, _ option: Int32, seconds: Int) {
        var limit = timeval(tv_sec: seconds, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, option, &limit, socklen_t(MemoryLayout<timeval>.size))
    }
}
