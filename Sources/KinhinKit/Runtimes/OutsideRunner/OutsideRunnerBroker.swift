import Foundation
import Synchronization

/// Listens for the shims and has each request done. The socket is the only thing that leads out of the runner's
/// sandbox, besides its HTTPS connections.
final class OutsideRunnerBroker: Sendable {
    typealias Handler = @Sendable (OutsideRunnerRequest, any OutsideRunnerOutput) async throws -> Int32

    private let descriptor: Int32
    private let vm: String
    private let handler: Handler
    private let closed = Mutex(false)
    private let open = Mutex(0)
    /// Atlassian's scripts make a handful at a time.
    private static let maximumConnections = 32

    init(socket path: String, vm: String, handler: @escaping Handler) throws {
        self.vm = vm
        self.handler = handler
        // A leftover of a helper that was killed; the folder is this instance's own, and the caller holds its lock.
        unlink(path)
        descriptor = try OutsideRunnerFrame.withAddress(path, systemBind)
        guard chmod(path, 0o600) == 0, listen(descriptor, 16) == 0 else {
            let code = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            _ = systemClose(descriptor)
            throw code
        }
        signal(SIGPIPE, SIG_IGN)
        Thread.detachNewThread { [self] in takeShims() }
    }

    /// Hangs up on every shim and takes no more.
    func close() { closed.withLock { $0 = true } }

    private var isClosed: Bool { closed.withLock { $0 } }

    private func takeShims() {
        defer { _ = systemClose(descriptor) }
        while !isClosed {
            var ready = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, 100) > 0 else { continue }
            let fd = accept(descriptor, nil, nil)
            guard fd >= 0 else { continue }
            _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
            let admitted = open.withLock { open in
                guard open < Self.maximumConnections else { return false }
                open += 1
                return true
            }
            guard admitted, peerRunsAsCurrentUser(fd) else {
                if admitted { open.withLock { $0 -= 1 } }
                _ = systemClose(fd)
                continue
            }
            Thread.detachNewThread { [self] in
                serve(fd)
                _ = systemClose(fd)
                open.withLock { $0 -= 1 }
            }
        }
    }

    /// One request. A shim that goes away cancels its work: that is how the runner ends a step.
    private func serve(_ fd: Int32) {
        // A shim writes its request at once.
        var limit = timeval(tv_sec: 10, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        guard let frame = OutsideRunnerFrame.receive(from: fd), frame.kind == .request else { return }
        let reply = Reply(fd)
        let ended = Locked(false)
        let work = Task.detached { [self] in
            reply.exit(await answer(frame.payload, reply))
            ended.withLock { $0 = true }
        }
        var hungUp = false
        while !ended.withLock({ $0 }) {
            if hungUp {
                usleep(20_000)
                continue
            }
            var ready = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            // Nothing more is expected from a shim: whatever arrives, its end included, ends the request.
            guard poll(&ready, 1, 50) > 0 || isClosed else { continue }
            hungUp = true
            // Frees a writer the shim no longer reads from.
            _ = shutdown(fd, Int32(SHUT_RDWR))
            work.cancel()
        }
    }

    private func answer(_ payload: Data, _ reply: Reply) async -> Int32 {
        do {
            let request = try JSONDecoder().decode(OutsideRunnerFrame.Request.self, from: payload)
            return try await handler(
                try OutsideRunnerRequest.parse(tool: request.tool, arguments: request.arguments), reply)
        } catch is CancellationError {
            return 130
        } catch {
            let why = LogRedactor.redact(error.localizedDescription)
            Log.warn(vm, "a call of the runner failed: \(why)")
            reply.write(Data("kinhin: \(why)\n".utf8), to: .stderr)
            return 1
        }
    }

    private final class Reply: OutsideRunnerOutput, Sendable {
        /// False once the shim is gone.
        private let listening = Mutex(true)
        private let fd: Int32

        init(_ fd: Int32) { self.fd = fd }

        func write(_ data: Data, to stream: OutsideRunnerFrame.Stream) {
            send(OutsideRunnerFrame.output(data, to: stream))
        }

        func exit(_ status: Int32) { send([.exit(status)]) }

        private func send(_ frames: [OutsideRunnerFrame]) {
            listening.withLock { listening in
                for frame in frames where listening { listening = frame.send(to: fd) }
            }
        }
    }
}

/// The shims' side: `kinhin __outside-runner-relay <socket> <tool> [arguments…]`, run in the runner's sandbox.
public enum OutsideRunnerRelay {
    public static let command = "__outside-runner-relay"

    /// Passes the request on, prints what comes back and returns the exit status.
    public static func run(_ arguments: [String]) -> Int32 {
        guard arguments.count >= 2 else { return fail("needs a socket and a tool") }
        let request = OutsideRunnerFrame.Request(tool: arguments[1], arguments: Array(arguments.dropFirst(2)))
        do {
            let payload = try JSONEncoder().encode(request)
            guard payload.count <= OutsideRunnerFrame.maximumPayload else { return fail("the command is too long") }
            let fd = try OutsideRunnerFrame.withAddress(arguments[0], connect)
            defer { _ = systemClose(fd) }
            guard OutsideRunnerFrame(kind: .request, payload: payload).send(to: fd) else {
                return fail("kinhin's helper went away")
            }
            while let frame = OutsideRunnerFrame.receive(from: fd) {
                switch frame.kind {
                case .stdout: guard OutsideRunnerFrame.writeAll(frame.payload, to: 1) else { return 1 }
                case .stderr: guard OutsideRunnerFrame.writeAll(frame.payload, to: 2) else { return 1 }
                case .exit: return Int32(frame.payload.first ?? 1)
                case .request: return fail("an answer it cannot read")
                }
            }
            return fail("kinhin's helper went away")
        } catch {
            return fail("cannot reach kinhin's helper: \(error.localizedDescription)")
        }
    }

    private static func fail(_ why: String) -> Int32 {
        _ = OutsideRunnerFrame.writeAll(Data("kinhin relay: \(why)\n".utf8), to: 2)
        return 1
    }
}
