import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - Pushed runs

/// Forges whose demand arrives with its registration material
/// (`ForgeRegistration.pushed`, Kinhin Relay): the lifecycle claims one pushed
/// JIT config per instance, reports when its runner starts, feeds it usage
/// samples, and reports when it ends. Each instance hosts exactly one runner.
protocol ForgeWithPushedRuns: Forge {
    /// Binds a waiting run to `runnerName` and returns its JIT config, or nil
    /// when no run waits for `runtime`'s pool (another instance took it).
    func claimPushedRun(runnerName: String, runtime: RuntimeID?) async -> PushedRun?
    /// The runner started; `cpus`/`memoryMB` are the instance's shape, for usage.
    func pushedRunnerStarted(_ runnerName: String, cpus: Int, memoryMB: Int) async
    /// One usage sample of the runner's instance (`UsageSampler`'s reading).
    func recordPushedRunnerUsage(_ runnerName: String, _ usage: ResourceUsage, perInstanceCores: Bool) async
    /// The runner is gone: exited cleanly (`succeeded`), failed, or its instance
    /// was torn down first. Idempotent.
    func pushedRunnerEnded(_ runnerName: String, succeeded: Bool, message: String?) async
}

/// A run an instance claimed.
struct PushedRun: Sendable, Equatable {
    let jitConfig: String
    /// Whether the job may write its repo's tool cache (default-branch jobs only).
    let savesCache: Bool
    let repository: String?
}

// MARK: - Forge adapter

/// The `Forge` adapter for a Kinhin Relay account. kinhin is the machine:
/// demand arrives over the `RelayListener` socket as `run` messages, each with
/// a JIT config for exactly one GitHub job, so there is nothing to poll, no
/// runner to register or delete, and no GitHub token on this Mac. The runner
/// list is what the listener knows: a claimed run's runner is online and busy
/// from its start until the engine reports it ended.
struct RelayForge: ForgeWithListeners, ForgeWithPushedRuns {
    let id: ForgeID = .kinhinRelay
    let name = "kinhin-relay"
    let account: String
    let labels: [String] = []
    let registration: ForgeRegistration = .pushed
    let exitSemantics: ForgeExitSemantics = .deregisters
    let credentials: ForgeCredentials
    let listener: RelayListener
    let client: RelayClient

    var listeners: [any ForgeListener] { [listener] }
    /// Relay jobs carry their repo, and a machine serves many.
    var attributesByRepo: Bool { true }

    init(account: String, credentials: RelayCredentials, listener: RelayListener, session: URLSession? = nil) {
        self.account = account
        self.credentials = ForgeCredentials(
            forge: .kinhinRelay, token: credentials.token, scope: credentials.machineID,
            instance: credentials.server.absoluteString)
        self.listener = listener
        self.client = RelayClient(server: credentials.server, session: session)
    }

    /// Builds the forge and, when asked, checks the machine token with the server first.
    static func make(
        account: String, credentials: RelayCredentials, listener: RelayListener, verify: Bool,
        session: URLSession? = nil
    ) async throws -> RelayForge {
        let forge = RelayForge(account: account, credentials: credentials, listener: listener, session: session)
        if verify { _ = try await forge.client.machine(token: credentials.token).me() }
        return forge
    }

    func registrationURL() -> String { credentials.instance ?? RelayCredentials.defaultServer }

    func mintRegistrationToken() async throws -> String {
        throw EngineError.registrationFailed(vm: account, stderr: "Kinhin Relay pushes each job's JIT config")
    }

    func registrationTokens(runnerNames: [String], labels: [String]) async throws -> [String: String] {
        throw EngineError.registrationFailed(vm: account, stderr: "Kinhin Relay pushes each job's JIT config")
    }

    func runners() async throws -> [ForgeRunner] { await listener.runners() }

    /// Nothing to delete: a JIT runner removes itself from GitHub when its job ends.
    func deleteRunner(id: String) async throws {}

    func queuedJobs() async throws -> [ForgeJob] { await listener.queuedJobs() }

    func runningJobs() async throws -> [ForgeJob] { await listener.runningJobs() }

    // MARK: - Pushed runs

    func claimPushedRun(runnerName: String, runtime: RuntimeID?) async -> PushedRun? {
        await listener.claim(runnerName: runnerName, runtime: runtime).map {
            PushedRun(jitConfig: $0.jitConfig, savesCache: $0.savesCache, repository: $0.repository)
        }
    }

    func pushedRunnerStarted(_ runnerName: String, cpus: Int, memoryMB: Int) async {
        await listener.runnerStarted(runnerName, cpus: cpus, memoryMB: memoryMB)
    }

    func recordPushedRunnerUsage(_ runnerName: String, _ usage: ResourceUsage, perInstanceCores: Bool) async {
        await listener.recordUsage(runnerName, usage, perInstanceCores: perInstanceCores)
    }

    func pushedRunnerEnded(_ runnerName: String, succeeded: Bool, message: String?) async {
        await listener.runnerEnded(runnerName, succeeded: succeeded, message: message)
    }

    // MARK: - Settings

    /// The machine's settings for a run claimed now: read from Relay (so a change applies to the next job), else the
    /// last ones read, else `RelayMachineSettings.fallback` (local network off, no caches).
    func runSettings() async -> RelayMachineSettings {
        do {
            let settings = try await client.machine(token: await listener.token).settings()
            await listener.rememberSettings(settings)
            return settings
        } catch {
            Log.warn(
                "relay", "couldn't read the machine's settings, using the last ones: \(error.localizedDescription)")
            return await listener.lastSettings ?? .fallback
        }
    }

    // MARK: - Pause

    /// Pauses or resumes the machine on Relay, so its dashboard agrees with kinhin.
    func setPaused(_ paused: Bool) async throws {
        try await client.machine(token: await listener.token).setPaused(paused)
    }
}
