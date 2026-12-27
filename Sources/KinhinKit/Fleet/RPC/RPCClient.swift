import Foundation

// MARK: - Client

/// Client for talking to a running daemon.
public struct RPCClient: Sendable {
    let socketURL: URL
    /// Most bytes one response line may hold before the call fails.
    let maxResponseBytes: Int

    /// 16 MiB: far above the largest legitimate answer (status, pipeline logs).
    static let defaultMaxResponseBytes = 16 * 1024 * 1024

    public init(socketURL: URL = RPCPaths.socket) {
        self.init(socketURL: socketURL, maxResponseBytes: Self.defaultMaxResponseBytes)
    }

    init(socketURL: URL, maxResponseBytes: Int) {
        self.socketURL = socketURL
        self.maxResponseBytes = maxResponseBytes
    }

    /// An unreachable or misbehaving daemon simply reads as "not alive";
    /// callers only branch on the boolean. The ping gets a short deadline:
    /// a wedged daemon must not stall app launch or a CLI command.
    public static func isDaemonAlive(socketURL: URL = RPCPaths.socket) -> Bool {
        guard FileManager.default.fileExists(atPath: socketURL.path) else { return false }
        do {
            return try RPCClient(socketURL: socketURL).send(method: .ping, timeout: 2).ok
        } catch {
            return false
        }
    }

    /// Runs blocking client calls on a dedicated thread and resumes the
    /// caller with the result, so an async caller (the app's main actor, the
    /// cooperative pool) never waits on the socket itself:
    /// `try await client.perform { try $0.status() }`.
    @discardableResult
    public func perform<T: Sendable>(_ body: @escaping @Sendable (RPCClient) throws -> T) async throws -> T {
        let client = self
        return try await withCheckedThrowingContinuation { continuation in
            let thread = Thread {
                continuation.resume(with: Result { try body(client) })
            }
            thread.name = "kinhin.rpc.client"
            thread.start()
        }
    }

    /// Pings the daemon. A daemon that predates the protocol/version fields
    /// answers `pong` only: those come back nil.
    public func ping(timeout: TimeInterval = 2) throws -> PingReply {
        let response = try Self.requireOK(send(method: .ping, timeout: timeout))
        guard let payload = response.payload,
            // An older daemon answers a bare pong (documented above); the versions then read nil.
            let reply = try? JSONDecoder().decode(PingReply.self, from: payload)
        else { return PingReply(pong: true, protocolVersion: nil, version: nil, capabilities: nil) }
        return reply
    }

    /// The daemon's fleet status.
    /// `includeUsage: false` asks the daemon to skip CPU/RAM sampling (the
    /// request then carries a payload; the default sends none, exactly as
    /// before, so any daemon version understands it).
    public func status(includeUsage: Bool = true) throws -> FleetStatus {
        let payload = includeUsage ? nil : try JSONEncoder().encode(Daemon.StatusRequest(includeUsage: false))
        let response = try command(.status, payload: payload)
        guard let payload = response.payload else { throw RPCError.rejected("daemon returned no status payload") }
        return try JSONDecoder().decode(FleetStatus.self, from: payload)
    }

    /// The live pipeline `vmID` is running, or nil when it runs none (or the
    /// daemon predates the call: it answers a decode error, never a payload).
    public func pipelineDetail(vmID: String) throws -> PipelineDetail? {
        let payload = try JSONEncoder().encode(Daemon.VMDeleteRequest(id: vmID))
        let response = try command(.pipelineDetail, payload: payload)
        guard let data = response.payload else { return nil }
        return try JSONDecoder().decode(PipelineDetail.self, from: data)
    }

    /// The output of a step (or job, with no `stepIndex`) of `vmID`'s pipeline;
    /// nil when there is none to show.
    public func pipelineLog(vmID: String, jobID: String, stepIndex: Int?) throws -> PipelineLog? {
        let payload = try JSONEncoder().encode(
            Daemon.PipelineLogRequest(id: vmID, jobID: jobID, stepIndex: stepIndex))
        let response = try command(.pipelineLog, payload: payload)
        guard let data = response.payload else { return nil }
        return try JSONDecoder().decode(PipelineLog.self, from: data)
    }

    /// Starts a benchmark run in the daemon and returns its run id. A daemon that predates benchmarks
    /// does not know the method and says so.
    public func benchStart(_ options: BenchmarkOptions) throws -> String {
        do {
            let response = try command(.benchStart, payload: JSONEncoder().encode(options))
            guard let payload = response.payload else { throw RPCError.rejected("daemon returned no run id") }
            return try JSONDecoder().decode(Daemon.BenchStartReply.self, from: payload).runID
        } catch RPCError.rejected("undecodable request") {
            throw BenchmarkError.unsupported("this daemon predates benchmarks — restart it after updating kinhin")
        }
    }

    /// The status of a benchmark run (the most recent when `runID` is nil).
    public func benchStatus(runID: String?) throws -> BenchmarkRunStatus {
        let response = try command(.benchStatus, payload: JSONEncoder().encode(Daemon.BenchStatusRequest(runID: runID)))
        guard let payload = response.payload else { throw RPCError.rejected("daemon returned no benchmark status") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BenchmarkRunStatus.self, from: payload)
    }

    /// Cancels a running benchmark (the latest when `runID` is nil); false when none is running.
    @discardableResult
    public func benchCancel(runID: String?) throws -> Bool {
        do {
            try command(.benchCancel, payload: JSONEncoder().encode(Daemon.BenchStatusRequest(runID: runID)))
            return true
        } catch RPCError.rejected(let why) where why.contains("no benchmark run") {
            return false
        }
    }

    /// The healing agent's policy and journal. A daemon that predates healing
    /// does not know the method and says so.
    public func healingStatus() throws -> HealingSnapshot {
        do {
            let response = try command(.healingStatus)
            guard let payload = response.payload else { throw RPCError.rejected("daemon returned no healing status") }
            return try JSONDecoder().decode(HealingSnapshot.self, from: payload)
        } catch RPCError.rejected("undecodable request") {
            throw RPCError.rejected("this daemon predates healing — restart it after updating kinhin")
        }
    }

    /// The daemon's last log lines.
    public func logs() throws -> [Log.Entry] {
        let response = try Self.requireOK(try send(method: .logs))
        return try JSONDecoder().decode([Log.Entry].self, from: response.payload ?? Data("[]".utf8))
    }

    /// What the daemon's telemetry pipeline is doing. A daemon that predates the method says so.
    public func telemetryStatus() throws -> TelemetryStatus {
        do {
            let response = try command(.telemetryStatus)
            guard let payload = response.payload else { throw RPCError.rejected("daemon returned no telemetry status") }
            return try JSONDecoder().decode(TelemetryStatus.self, from: payload)
        } catch RPCError.rejected("undecodable request") {
            throw RPCError.rejected("this daemon predates telemetry status — restart it after updating kinhin")
        }
    }

    /// The daemon's ETA store status: enabled, whether the store has history, and
    /// the queue-clear ETA estimate. A daemon that predates ETA answers with a
    /// decode error that reads as "not supported".
    public func etaStatus() throws -> ETAStatus {
        do {
            let response = try command(.etaStatus)
            guard let payload = response.payload else { throw RPCError.rejected("daemon returned no eta status") }
            return try JSONDecoder().decode(ETAStatus.self, from: payload)
        } catch RPCError.rejected("undecodable request") {
            throw RPCError.rejected("this daemon predates ETA — restart it after updating kinhin")
        }
    }

    /// Ask the daemon to clear the ETA store's history.
    public func etaClear() throws {
        _ = try etaCommand(.etaClear)
    }

    /// Ask the daemon to rebuild the ETA store's history from finished-job
    /// timings. A daemon that predates the reply returns an empty ok response;
    /// treat that as rebuilt so older daemons keep their old behavior.
    public func etaRebuild() throws -> ETARebuildReply {
        let response = try etaCommand(.etaRebuild)
        guard let payload = response.payload else {
            return ETARebuildReply(enabled: true, rebuilt: true)
        }
        return try JSONDecoder().decode(ETARebuildReply.self, from: payload)
    }

    /// Approves (`approve: true`) or dismisses a healing event.
    public func healingDecide(id: String, approve: Bool) throws {
        do {
            try command(
                approve ? .healingApprove : .healingDismiss,
                payload: JSONEncoder().encode(Daemon.HealingEventRequest(id: id)))
        } catch RPCError.rejected("undecodable request") {
            throw RPCError.rejected("this daemon predates healing — restart it after updating kinhin")
        }
    }

    /// Ask the daemon to swap its PAT (it must already be in the Keychain).
    public func replaceToken(pat: String) throws {
        try command(.replaceToken, payload: JSONEncoder().encode(TokenReplaceRequest(pat: pat)))
    }

    /// Ask the daemon to swap one account's token (already in the Keychain).
    public func replaceAccountToken(account: String, token: String) throws {
        try command(
            .replaceAccountToken,
            payload: JSONEncoder().encode(AccountTokenReplaceRequest(account: account, token: token)))
    }

    /// Ask the daemon to reload config.yaml. The file is the source of
    /// truth — it was already validated before being written.
    public func reloadConfig() throws {
        try command(.reloadConfig)
    }

    /// Ask the daemon to swap its ETA store's history (clear or rebuild).
    private func etaCommand(_ method: RPCMethod) throws -> RPCResponse {
        try command(method, payload: JSONEncoder().encode(ETAStoreRequest()))
    }

    /// Like `send`, but a response the daemon rejected (`ok == false`) throws
    /// `RPCError.rejected` — for callers that only care whether the command worked.
    @discardableResult
    public func command(_ method: RPCMethod, payload: Data? = nil) throws -> RPCResponse {
        try Self.requireOK(send(method: method, payload: payload))
    }

    static func requireOK(_ response: RPCResponse) throws -> RPCResponse {
        guard response.ok else { throw RPCError.rejected(response.error ?? "unknown error") }
        return response
    }

    public func send(method: RPCMethod, payload: Data? = nil, timeout: TimeInterval = 60) throws -> RPCResponse {
        guard FileManager.default.fileExists(atPath: socketURL.path) else {
            throw RPCError.connectionFailed(socketURL.path)
        }

        let fd = socket(AF_UNIX, streamSocketType, 0)
        guard fd >= 0 else { throw RPCError.connectionFailed(socketURL.path) }
        defer { close(fd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketURL.path.utf8)
        guard pathBytes.count < 104 else { throw RPCError.socketPathTooLong }
        withUnsafeMutableBytes(of: &addr.sun_path) { dest in
            dest.copyBytes(from: pathBytes)
        }
        let connectResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                connect(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else { throw RPCError.connectionFailed(socketURL.path) }

        let request = RPCRequest(id: Int.random(in: 1...1_000_000), method: method, payload: payload)
        let encoder = JSONEncoder()
        var line = try encoder.encode(request)
        line.append(0x0A)

        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        try file.write(contentsOf: line)

        // Blocking read with a total deadline via poll(), and a cap on what a daemon may stream back.
        let deadline = Date().addingTimeInterval(timeout)
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while Date() < deadline {
            var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&pfd, 1, 1000)
            if ready < 0, errno == EINTR { continue }
            if ready < 0 { break }
            guard ready > 0 else { continue }
            let count = chunk.withUnsafeMutableBytes { systemRead(fd, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            if count <= 0 { break }
            buffer.append(contentsOf: chunk[0..<count])
            if buffer.count > maxResponseBytes { throw RPCError.responseTooLarge }
            if buffer.last == 0x0A { break }
        }
        guard buffer.last == 0x0A, !buffer.isEmpty else { throw RPCError.timeout }

        return try JSONDecoder().decode(RPCResponse.self, from: buffer)
    }
}
