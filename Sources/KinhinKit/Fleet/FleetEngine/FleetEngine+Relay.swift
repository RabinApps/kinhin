import Foundation

// FleetEngine — Kinhin Relay accounts (opt-in). Nothing here runs unless the
// config has a `forge: kinhin-relay` account.
extension FleetEngine {
    /// The listener for one Relay account. Every closure captures the engine
    /// weakly, as the scale-set listeners do: the engine owns the listener.
    func makeRelayListener(account: AccountConfig, credentials: RelayCredentials) -> RelayListener {
        let name = account.name
        let client = RelayClient(server: credentials.server)
        return RelayListener(
            account: name, credentials: credentials,
            connector: URLSessionRelaySocketConnector(),
            facts: { [weak self] in
                self?.relayFleetFacts()
                    ?? RelayFleetFacts(pools: [:], runnerVersion: RunnerVersionResolver.fallback.github)
            },
            saveToken: { token in try KeychainTokenStore.save(token, forge: .kinhinRelay, name: name) },
            onDemandUpdate: { [weak self] in self?.pollSoon() },
            clientRange: { await client.clientRange() })
    }

    /// The pools Relay jobs can run in: job slots right now and instance shape; the runner version and the disk.
    func relayFleetFacts() -> RelayFleetFacts {
        let config = self.config
        var pools: [RuntimeID: RelayPoolFacts] = [:]
        for runtime in router.snapshot.model.pools.keys {
            let shape = RuntimeCapacity.shape(of: runtime, in: config)
            pools[runtime] = RelayPoolFacts(
                slots: scaleSetJobCapacity(for: runtime), cpus: shape.cpu, memoryMB: shape.memoryGB * 1024)
        }
        return RelayFleetFacts(
            pools: pools, runnerVersion: RunnerVersionResolver.fallback.github, disk: Self.relayDisk())
    }

    /// Free and total space on the volume instances live on, in MB.
    static func relayDisk() -> RelayStatus.Disk? {
        #if canImport(Darwin)
            let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
            // A volume that can't be read just leaves the disk out of the status.
            guard let values = try? Paths.appSupport.resourceValues(forKeys: keys),
                let free = values.volumeAvailableCapacityForImportantUsage, let total = values.volumeTotalCapacity,
                total > 0
            else { return nil }
            return RelayStatus.Disk(freeMb: Int(free / 1_048_576), totalMb: total / 1_048_576)
        #else
            let keys: Set<URLResourceKey> = [.volumeAvailableCapacityKey, .volumeTotalCapacityKey]
            // A volume that can't be read just leaves the disk out of the status.
            guard let values = try? Paths.appSupport.resourceValues(forKeys: keys),
                let free = values.volumeAvailableCapacity, let total = values.volumeTotalCapacity, total > 0
            else { return nil }
            return RelayStatus.Disk(freeMb: free / 1_048_576, totalMb: total / 1_048_576)
        #endif
    }

    /// The attached Relay forges.
    func relayForges() -> [RelayForge] {
        forgeState.withLock { state in state.byPlatform.values.compactMap { $0 as? RelayForge } }
    }

    /// Tells Relay this machine is paused or resumed, so its dashboard agrees
    /// with kinhin. Best effort: a Relay that can't be reached keeps routing
    /// until it can, and the local pause still holds.
    func syncRelayPause(_ paused: Bool) async {
        for forge in relayForges() {
            await bestEffortAsync("relay", paused ? "pausing on Kinhin Relay" : "resuming on Kinhin Relay") {
                try await forge.setPaused(paused)
            }
        }
    }

    /// Whether a Relay job is running on this Mac (the app's "Quit When It's Done").
    public func relayJobRunning() async -> Bool {
        for forge in relayForges() where await forge.listener.hasBoundRuns() { return true }
        return false
    }

    /// Quit When It's Done: while on, every Relay account takes no new job and hands back those still waiting.
    public func setRelayDraining(_ on: Bool) async {
        for forge in relayForges() { await forge.listener.setDraining(on) }
    }

    /// Each Relay account's connection, for `kinhin status` and the app.
    public func relayStatus() async -> [RelayAccountStatus] {
        var out: [RelayAccountStatus] = []
        for forge in relayForges().sorted(by: { $0.account < $1.account }) {
            let snapshot = await forge.listener.snapshot()
            out.append(
                RelayAccountStatus(
                    account: forge.account, connected: snapshot.connected, paused: snapshot.paused,
                    pausedBy: snapshot.pausedBy, queued: snapshot.queued, running: snapshot.running,
                    waiting: snapshot.waiting.jobs, spilledLastHour: snapshot.waiting.spilled.count,
                    error: snapshot.lastError?.errorDescription,
                    oldestWaitingSince: snapshot.waiting.queue.map(\.since).min().map {
                        Date(timeIntervalSince1970: Double($0) / 1000)
                    },
                    failedJobs: snapshot.finished.filter { $0.conclusion == "failure" }.map {
                        RelayFailedJob(jobID: $0.jobId, message: $0.message)
                    }))
        }
        return out
    }
}

/// One Relay account's connection as the status surfaces show it.
public struct RelayAccountStatus: Sendable, Equatable, Codable {
    public let account: String
    public let connected: Bool
    public let paused: Bool
    public let pausedBy: String?
    /// Runs waiting here for an instance to start.
    public let queued: Int
    public let running: Int
    /// Jobs Relay says wait for a slot on this machine (its `waiting` message).
    public let waiting: Int
    /// Jobs in the last hour that went elsewhere because every slot here was busy.
    public let spilledLastHour: Int
    public let error: String?
    /// When the longest-waiting job started to wait; nil when none waits (and from a daemon predating the field).
    public var oldestWaitingSince: Date?
    /// The recent jobs that ran here and failed, oldest first, for the app's failed-job notification.
    public var failedJobs: [RelayFailedJob]?

    public init(
        account: String, connected: Bool, paused: Bool, pausedBy: String?, queued: Int, running: Int, waiting: Int,
        spilledLastHour: Int, error: String?, oldestWaitingSince: Date? = nil, failedJobs: [RelayFailedJob]? = nil
    ) {
        self.account = account
        self.connected = connected
        self.paused = paused
        self.pausedBy = pausedBy
        self.queued = queued
        self.running = running
        self.waiting = waiting
        self.spilledLastHour = spilledLastHour
        self.error = error
        self.oldestWaitingSince = oldestWaitingSince
        self.failedJobs = failedJobs
    }
}

/// A Relay job that ran on this Mac and failed: its GitHub job id and Relay's one-line reason.
public struct RelayFailedJob: Sendable, Equatable, Codable {
    public let jobID: Int
    public let message: String

    public init(jobID: Int, message: String) {
        self.jobID = jobID
        self.message = message
    }
}
