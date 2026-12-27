import Foundation

/// What a fleet client (the app's `FleetController`, the CLI's stop/pause/resume,
/// the MCP control tools) needs from whoever runs the fleet. `FleetBackend` is
/// the production conformance; tests substitute a fake with no engine or
/// daemon behind it.
public protocol FleetServing: Sendable {
    func status() async throws -> FleetStatus
    /// `includeUsage: false` skips the CPU/RAM sampling for a poll nobody is
    /// looking at. Conformers that predate the option get the full status.
    func status(includeUsage: Bool) async throws -> FleetStatus
    func start() async throws
    func stop() async throws
    func setPaused(_ paused: Bool) async throws
    func deleteVM(id: String) async throws
    /// The live pipeline (jobs and steps) a VM is running; nil when it runs none.
    func pipelineDetail(vmID: String) async throws -> PipelineDetail?
    /// The output of a step (or job, with no `stepIndex`) of a VM's pipeline.
    func pipelineLog(vmID: String, jobID: String, stepIndex: Int?) async throws -> PipelineLog?
    /// Hand a token already saved in the Keychain to the fleet.
    func rotate(_ target: CredentialRotation.Target, token: String) async throws
    /// Requeue the queued jobs for one forge (org scope covers every repo).
    func requeueQueuedJobs(for forge: ForgeID) async throws
    /// Mark the queued jobs for one forge as skipped.
    func skipQueuedJobs(for forge: ForgeID) async throws
    /// "Run next": the next instance starts for this queued job's runtime (a queued job's id or a prefix). Pins are
    /// ordered; `index` (0-based among the pins) places the job, and moves it when it is already pinned. Nil: last.
    func pinQueuedJob(id: String, at index: Int?) async throws
    /// Clear a "run next" pin.
    func unpinQueuedJob(id: String) async throws
    /// Start a benchmark run (it pauses the fleet while it measures); returns the run id.
    func benchStart(_ options: BenchmarkOptions) async throws -> String
    /// Progress, partial results and the finished report of a run (the latest when nil).
    func benchStatus(runID: String?) async throws -> BenchmarkRunStatus
    /// Cancel a running benchmark; false when none was running.
    func benchCancel(runID: String?) async throws -> Bool
    /// The healing agent's policy and journal.
    func healingStatus() async throws -> HealingSnapshot
    /// Carry out a healing fix that waits for approval (it runs in the background).
    func approveHealing(id: String) async throws
    /// Close a pending or surfaced healing event.
    func dismissHealing(id: String) async throws
    /// Tell whoever runs the fleet to read config.yaml again.
    func reloadConfig() async throws
    /// The log lines of the process that runs the fleet; empty when that is the caller's own.
    func logEntries() async throws -> [Log.Entry]
    /// A short name for log lines.
    var logName: String { get }

    /// The shared ETA store status.
    func etaStatus() async throws -> ETAStatus
    /// Clear the ETA store's history.
    func etaClear() async throws
    /// Rebuild the ETA store's history from finished-job timings.
    func etaRebuild() async throws
}

extension FleetServing {
    public func status(includeUsage: Bool) async throws -> FleetStatus { try await status() }

    public func logEntries() async throws -> [Log.Entry] { [] }
    public func reloadConfig() async throws {}

    /// A conformer with no queue behind it cannot pin.
    public func pinQueuedJob(id: String, at index: Int?) async throws { throw EngineError.unknownQueuedJob(id) }
    public func pinQueuedJob(id: String) async throws { try await pinQueuedJob(id: id, at: nil) }
    public func unpinQueuedJob(id: String) async throws {}

    public func benchStart(_ options: BenchmarkOptions) async throws -> String {
        throw BenchmarkError.unsupported("\(logName) cannot run benchmarks")
    }

    public func benchStatus(runID: String?) async throws -> BenchmarkRunStatus {
        throw BenchmarkError.unsupported("\(logName) cannot run benchmarks")
    }

    public func benchCancel(runID: String?) async throws -> Bool {
        throw BenchmarkError.unsupported("\(logName) cannot run benchmarks")
    }

    /// From the status: every conformer that reports a status reports healing.
    public func healingStatus() async throws -> HealingSnapshot {
        guard let healing = try await status(includeUsage: false).healing else {
            throw EngineError.healingFailed("\(logName) does not report healing")
        }
        return healing
    }

    public func approveHealing(id: String) async throws {
        throw EngineError.healingFailed("\(logName) cannot approve healing fixes")
    }

    public func dismissHealing(id: String) async throws {
        throw EngineError.healingFailed("\(logName) cannot dismiss healing events")
    }

    /// Conformers that predate ETA cannot answer ETA calls.
    public func etaStatus() async throws -> ETAStatus {
        throw EngineError.unsupportedETA(logName)
    }

    public func etaClear() async throws {
        throw EngineError.unsupportedETA(logName)
    }

    public func etaRebuild() async throws {
        throw EngineError.unsupportedETA(logName)
    }
}

/// Whoever runs the fleet for this app: an engine in this process, or the
/// background daemon over RPC (off the main thread). Every fleet action goes
/// through here, so callers never branch on which one is live.
public enum FleetBackend: Sendable {
    case inProcess(FleetEngine)
    case daemon(RPCClient)

    /// The in-process engine, when this app runs the fleet itself.
    public var engine: FleetEngine? {
        if case .inProcess(let engine) = self { return engine }
        return nil
    }

    public func status() async throws -> FleetStatus {
        try await status(includeUsage: true)
    }

    public func status(includeUsage: Bool) async throws -> FleetStatus {
        switch self {
        case .inProcess(let engine): return await engine.status(includeUsage: includeUsage)
        case .daemon(let client): return try await client.perform { try $0.status(includeUsage: includeUsage) }
        }
    }

    public func start() async throws {
        switch self {
        case .inProcess(let engine): await engine.start()
        case .daemon(let client): try await client.perform { try $0.command(.start) }
        }
    }

    public func stop() async throws {
        switch self {
        case .inProcess(let engine): await engine.stop()
        case .daemon(let client): try await client.perform { try $0.command(.stop) }
        }
    }

    public func setPaused(_ paused: Bool) async throws {
        switch self {
        case .inProcess(let engine): await engine.setPaused(paused)
        case .daemon(let client): try await client.perform { try $0.command(paused ? .pause : .resume) }
        }
    }

    public func deleteVM(id: String) async throws {
        switch self {
        case .inProcess(let engine):
            try await engine.deleteVM(id: id)
        case .daemon(let client):
            let payload = try JSONEncoder().encode(Daemon.VMDeleteRequest(id: id))
            try await client.perform { try $0.command(.deleteVM, payload: payload) }
        }
    }

    public func pipelineDetail(vmID: String) async throws -> PipelineDetail? {
        switch self {
        case .inProcess(let engine): return try await engine.pipelineDetail(vmID: vmID)
        case .daemon(let client): return try await client.perform { try $0.pipelineDetail(vmID: vmID) }
        }
    }

    public func pipelineLog(vmID: String, jobID: String, stepIndex: Int?) async throws -> PipelineLog? {
        switch self {
        case .inProcess(let engine): return try await engine.pipelineLog(vmID: vmID, jobID: jobID, stepIndex: stepIndex)
        case .daemon(let client):
            return try await client.perform { try $0.pipelineLog(vmID: vmID, jobID: jobID, stepIndex: stepIndex) }
        }
    }

    public func requeueQueuedJobs(for forge: ForgeID) async throws {
        switch self {
        case .inProcess(let engine): try await engine.requeueQueuedJobs(for: forge)
        case .daemon(let client):
            let payload = try JSONEncoder().encode(Daemon.ForgeJobsRequest(forge: forge))
            try await client.perform { try $0.command(.requeueQueuedJobs, payload: payload) }
        }
    }

    public func skipQueuedJobs(for forge: ForgeID) async throws {
        switch self {
        case .inProcess(let engine): try await engine.skipQueuedJobs(for: forge)
        case .daemon(let client):
            let payload = try JSONEncoder().encode(Daemon.ForgeJobsRequest(forge: forge))
            try await client.perform { try $0.command(.skipQueuedJobs, payload: payload) }
        }
    }

    public func pinQueuedJob(id: String, at index: Int?) async throws {
        switch self {
        case .inProcess(let engine): try await engine.pinQueuedJob(id: id, at: index)
        case .daemon(let client):
            let payload = try JSONEncoder().encode(Daemon.QueuedJobRequest(id: id, index: index))
            try await client.perform { try $0.command(.pinQueuedJob, payload: payload) }
        }
    }

    public func unpinQueuedJob(id: String) async throws {
        switch self {
        case .inProcess(let engine): try await engine.unpinQueuedJob(id: id)
        case .daemon(let client):
            let payload = try JSONEncoder().encode(Daemon.QueuedJobRequest(id: id))
            try await client.perform { try $0.command(.unpinQueuedJob, payload: payload) }
        }
    }

    public func rotate(_ target: CredentialRotation.Target, token: String) async throws {
        switch self {
        case .inProcess(let engine): await CredentialRotation.apply(target, token: token, to: engine)
        case .daemon(let client):
            try await client.perform { try CredentialRotation.notify(target, token: token, daemon: $0) }
        }
    }

    public func benchStart(_ options: BenchmarkOptions) async throws -> String {
        switch self {
        case .inProcess(let engine):
            return try BenchmarkRegistry.shared.start(options: options, environment: engine.benchmarkEnvironment())
        case .daemon(let client): return try await client.perform { try $0.benchStart(options) }
        }
    }

    public func benchStatus(runID: String?) async throws -> BenchmarkRunStatus {
        switch self {
        case .inProcess:
            guard let status = BenchmarkRegistry.shared.status(runID: runID) else {
                throw BenchmarkError.unknownRun(runID ?? "(none started)")
            }
            return status
        case .daemon(let client): return try await client.perform { try $0.benchStatus(runID: runID) }
        }
    }

    public func benchCancel(runID: String?) async throws -> Bool {
        switch self {
        case .inProcess: return BenchmarkRegistry.shared.cancel(runID: runID)
        case .daemon(let client): return try await client.perform { try $0.benchCancel(runID: runID) }
        }
    }

    public func healingStatus() async throws -> HealingSnapshot {
        switch self {
        case .inProcess(let engine): return await engine.healingStatus()
        case .daemon(let client): return try await client.perform { try $0.healingStatus() }
        }
    }

    public func approveHealing(id: String) async throws {
        switch self {
        case .inProcess(let engine): try await engine.approveHealing(id: id)
        case .daemon(let client): try await client.perform { try $0.healingDecide(id: id, approve: true) }
        }
    }

    public func dismissHealing(id: String) async throws {
        switch self {
        case .inProcess(let engine): try await engine.dismissHealing(id: id)
        case .daemon(let client): try await client.perform { try $0.healingDecide(id: id, approve: false) }
        }
    }

    /// An in-process engine is reloaded by whoever holds it.
    public func reloadConfig() async throws {
        guard case .daemon(let client) = self else { return }
        try await client.perform { try $0.reloadConfig() }
    }

    public func logEntries() async throws -> [Log.Entry] {
        switch self {
        case .inProcess: return []
        case .daemon(let client): return try await client.perform { try $0.logs() }
        }
    }

    public func etaStatus() async throws -> ETAStatus {
        switch self {
        case .inProcess(let engine): return try await engine.etaStatus()
        case .daemon(let client): return try await client.perform { try $0.etaStatus() }
        }
    }

    public func etaClear() async throws {
        switch self {
        case .inProcess(let engine): engine.etaClear()
        case .daemon(let client): try await client.perform { try $0.etaClear() }
        }
    }

    public func etaRebuild() async throws {
        switch self {
        case .inProcess(let engine): _ = await engine.etaRebuild()
        case .daemon(let client): _ = try await client.perform { try $0.etaRebuild() }
        }
    }

    public var logName: String {
        switch self {
        case .inProcess: return "in-process engine"
        case .daemon: return "daemon"
        }
    }
}

// MARK: - Start or attach

extension FleetBackend {
    /// The backend for a running daemon, or nil when none answers. The ping
    /// runs off the caller's thread (it blocks on the socket). After a restart,
    /// `retryCount` allows the daemon time to bind its socket before falling back.
    public static func attachToDaemon(client: RPCClient = RPCClient(), retryCount: Int = 0) async -> FleetBackend? {
        await attachToDaemon(client: client, retryCount: retryCount) {
            await Task.detached { RPCClient.isDaemonAlive(socketURL: client.socketURL) }.value
        }
    }

    /// Injectable readiness probe for deterministic restart-wait tests.
    static func attachToDaemon(
        client: RPCClient, retryCount: Int, isAlive: @Sendable () async -> Bool
    ) async -> FleetBackend? {
        for attempt in 0...max(0, retryCount) {
            if await isAlive() { return .daemon(client) }
            guard attempt < retryCount else { break }
            do {
                try await Task.sleep(for: .milliseconds(200))
            } catch {
                return nil  // Cancellation ends the readiness wait.
            }
        }
        return nil
    }

    /// Attach to a running daemon when there is one; otherwise run an engine
    /// in this process. `makeEngine` is only called with no daemon, and may
    /// return nil when the config cannot run a fleet yet (setup incomplete).
    public static func startOrAttach(
        client: RPCClient = RPCClient(),
        makeEngine: () async throws -> FleetEngine?
    ) async throws -> FleetBackend? {
        if let daemon = await attachToDaemon(client: client) { return daemon }
        return try await makeEngine().map { .inProcess($0) }
    }
}

extension FleetBackend: FleetServing {}
