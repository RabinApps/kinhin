import Foundation

/// Holds one Kinhin Relay machine connection and turns it into fleet demand,
/// the way `GitHubScaleSetListener` holds a scale-set session.
///
/// The socket speaks protocol v2 (`RelayWire`): kinhin's first request is
/// `Connect`, whose stream carries runs, pause changes, rotated tokens, waiting
/// jobs, finished jobs and update requests. Each `run` carries a GitHub JIT
/// config for exactly one job in one pool. A run waits here as queued demand
/// until the engine spawns an instance for it and claims it (`claim`), which
/// binds it to that instance's runner; the engine then reports the runner's
/// start and end, and the listener sends JobUpdate started/finished/failed
/// with the job's usage. Runs the machine can't take are declined at once so
/// the gateway sends them elsewhere.
///
/// The connection reconnects with backoff, rotates its token when the gateway
/// asks, and stops for good only when the token was revoked, another program
/// took the machine over, or the server needs a newer kinhin.
actor RelayListener: ForgeListener {
    /// A run claimed by an instance.
    struct Binding: Sendable {
        let run: RelayRun
        let runtime: RuntimeID
        var started = false
        var usage: RelayUsageSamples?
    }

    /// A queued run, the pool it goes to, and when it arrived.
    struct Pending: Sendable {
        let run: RelayRun
        let runtime: RuntimeID
        let arrived: ContinuousClock.Instant
    }

    let account: String
    let machineID: String
    let server: URL
    var token: String
    let connector: any RelaySocketConnecting
    /// The fleet as Relay should see it, read for each Connect and Status.
    let facts: @Sendable () -> RelayFleetFacts
    /// Saves a rotated machine token in place of the old one (the Keychain in production).
    let saveToken: @Sendable (String) throws -> Void
    /// Wakes the engine's reconcile when demand changes.
    let onDemandUpdate: @Sendable () async -> Void
    /// GitHub's word on a job this machine ran (for a failed-job notification).
    let onJobFinished: @Sendable (RelayFinishedJob) async -> Void
    /// The kinhin versions the server accepts (`x-clients`), read before each connect.
    let clientRange: @Sendable () async -> RelayClientRange?
    let kinhinVersion: String
    let heartbeat: Duration
    /// How long a run may wait for an instance before it is declined, so the gateway can send it elsewhere.
    let claimTimeout: Duration
    let clock = ContinuousClock()
    /// Backoff waits (tests shorten them).
    let sleep: @Sendable (Duration) async throws -> Void

    var pending: [Pending] = []
    var bindings: [String: Binding] = [:]
    /// Job updates that could not be sent while disconnected, sent after the next Connect.
    var outbox: [RelayJobUpdate] = []
    var paused = false
    var pausedBy: String?
    var waiting = RelayWaiting(jobs: 0, queue: [], spilled: [], message: "")
    /// GitHub's conclusions for recent jobs, newest last.
    var finished: [RelayFinishedJob] = []
    var connected = false
    var isRunning = false
    var socket: (any RelaySocket)?
    var connectionTask: Task<Void, Never>?
    var heartbeatTask: Task<Void, Never>?
    /// Request ids, per socket.
    var nextRequestID = 0
    /// The open Connect stream's request id.
    var connectID: String?
    /// The runner version the gateway last heard on this socket.
    var saidRunnerVersion: String?
    var lastError: RelayError?
    /// Quit When It's Done: no new run is taken; those that arrive, and those still waiting, are handed back.
    var draining = false
    /// The machine's settings as last read from Relay (`RelayForge.runSettings`).
    var lastSettings: RelayMachineSettings?
    /// The gateway's last refusal, for the close that follows it.
    var protocolError: RelayProtocolError?
    /// The minimum from an `upgrade_required` item, for the 4003 close that follows it.
    var requiredMinimum: String?
    /// Gateway frames handled so far (transcript replays wait on it).
    var framesHandled = 0

    init(
        account: String, credentials: RelayCredentials, connector: any RelaySocketConnecting,
        facts: @escaping @Sendable () -> RelayFleetFacts, saveToken: @escaping @Sendable (String) throws -> Void,
        onDemandUpdate: @escaping @Sendable () async -> Void = {},
        onJobFinished: @escaping @Sendable (RelayFinishedJob) async -> Void = { _ in },
        clientRange: @escaping @Sendable () async -> RelayClientRange? = { nil },
        kinhinVersion: String = KinhinKit.kinhinVersion.current, heartbeat: Duration = .seconds(25),
        claimTimeout: Duration = .seconds(600),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.account = account
        self.machineID = credentials.machineID
        self.server = credentials.server
        self.token = credentials.token
        self.connector = connector
        self.facts = facts
        self.saveToken = saveToken
        self.onDemandUpdate = onDemandUpdate
        self.onJobFinished = onJobFinished
        self.clientRange = clientRange
        self.kinhinVersion = kinhinVersion
        self.heartbeat = min(heartbeat, RelayProtocol.maxStatusInterval)
        self.claimTimeout = claimTimeout
        self.sleep = sleep
    }

    // MARK: - Lifecycle

    func start() async {
        guard !isRunning else { return }
        isRunning = true
        lastError = nil
        connectionTask = Task { await self.stayConnected() }
    }

    func stop() async {
        isRunning = false
        let task = connectionTask
        connectionTask = nil
        task?.cancel()
        heartbeatTask?.cancel()
        heartbeatTask = nil
        await socket?.close(code: 1000, reason: "machine going offline")
        socket = nil
        await task?.value
        connected = false
        // Runs nobody claimed go back to the gateway, which sends them elsewhere once the socket is gone.
        pending = []
    }

    // MARK: - Demand

    /// Runs waiting for an instance, as fleet demand pinned to their pool.
    func queuedJobs() -> [ForgeJob] {
        pending.map { entry in
            let job = entry.run.job
            return ForgeJob(
                name: job.map { [$0.workflow, $0.name].compactMap { $0 }.joined(separator: " › ") }
                    ?? entry.run.routeId,
                runnerName: nil, repository: job?.repo, labels: nil, isFork: false, forkKnown: false,
                runtimeHint: entry.runtime)
        }
    }

    /// Runs bound to an instance, as running jobs.
    func runningJobs() -> [ForgeJob] {
        bindings.sorted { $0.key < $1.key }.map { name, binding in
            ForgeJob(
                name: binding.run.job?.name ?? binding.run.routeId, runnerName: name, repository: binding.run.job?.repo,
                runtimeHint: binding.runtime, isAssigned: true)
        }
    }

    /// Bound runners: online and busy once started, gone once ended.
    func runners() -> [ForgeRunner] {
        bindings.sorted { $0.key < $1.key }.compactMap { name, binding in
            binding.started ? ForgeRunner(id: name, name: name, busy: true, online: true) : nil
        }
    }

    /// Binds the oldest queued run for `runtime` to `runnerName` and returns its
    /// JIT config, or nil when none waits (another instance took it).
    func claim(runnerName: String, runtime: RuntimeID?) -> (jitConfig: String, savesCache: Bool, repository: String?)? {
        if let existing = bindings[runnerName] {
            return (existing.run.jitConfig, existing.run.savesCache, existing.run.job?.repo)
        }
        guard let index = pending.firstIndex(where: { runtime == nil || $0.runtime == runtime }) else { return nil }
        let entry = pending.remove(at: index)
        bindings[runnerName] = Binding(run: entry.run, runtime: entry.runtime)
        Log.info("relay", "\(runnerName) took job \(entry.run.routeId)")
        return (entry.run.jitConfig, entry.run.savesCache, entry.run.job?.repo)
    }

    /// The runner of `runnerName` started: JobUpdate started, and usage sampling begins with the instance's shape.
    func runnerStarted(_ runnerName: String, cpus: Int, memoryMB: Int) async {
        guard var binding = bindings[runnerName], !binding.started else { return }
        binding.started = true
        binding.usage = RelayUsageSamples(cpus: cpus, memoryMB: memoryMB)
        bindings[runnerName] = binding
        await send(RelayJobUpdate(routeId: binding.run.routeId, state: .started))
        await sendStatus()
    }

    /// One usage sample of the runner's instance.
    func recordUsage(_ runnerName: String, _ usage: ResourceUsage, perInstanceCores: Bool) {
        bindings[runnerName]?.usage?.add(usage, perInstanceCores: perInstanceCores)
    }

    /// The runner of `runnerName` is gone: `finished` when it exited cleanly,
    /// else `failed` with `message`. Idempotent: a runner already reported is ignored.
    func runnerEnded(_ runnerName: String, succeeded: Bool, message: String?) async {
        guard let binding = bindings.removeValue(forKey: runnerName) else { return }
        // A run whose runner never started (its instance could not be made) is handed back, so Relay sends it
        // elsewhere, rather than failed.
        let state: RelayJobUpdate.State = succeeded ? .finished : binding.started ? .failed : .declined
        let update = RelayJobUpdate(
            routeId: binding.run.routeId, state: state, message: message, usage: binding.usage?.usage)
        Log.info("relay", "job \(binding.run.routeId) on \(runnerName) \(update.state.rawValue)")
        await send(update)
        await sendStatus()
    }

    func rememberSettings(_ settings: RelayMachineSettings) { lastSettings = settings }

    static let drainingMessage = "This Mac is quitting once its running jobs end."

    /// Starts or stops Quit When It's Done. Starting hands back the runs still waiting for an instance.
    func setDraining(_ on: Bool) async {
        draining = on
        guard on, !pending.isEmpty else { return }
        let handedBack = pending
        pending = []
        for entry in handedBack {
            await send(RelayJobUpdate(routeId: entry.run.routeId, state: .declined, message: Self.drainingMessage))
        }
        await onDemandUpdate()
    }

    /// Whether a run is bound to an instance (starting or running).
    func hasBoundRuns() -> Bool { !bindings.isEmpty }

    // MARK: - Status surface

    struct Snapshot: Sendable, Equatable {
        var connected: Bool
        var paused: Bool
        var pausedBy: String?
        var queued: Int
        var running: Int
        var waiting: RelayWaiting
        var finished: [RelayFinishedJob]
        var lastError: RelayError?
    }

    func snapshot() -> Snapshot {
        Snapshot(
            connected: connected, paused: paused, pausedBy: pausedBy, queued: pending.count, running: bindings.count,
            waiting: waiting, finished: finished, lastError: lastError)
    }
}
