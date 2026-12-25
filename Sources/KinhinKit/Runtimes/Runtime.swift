import Foundation

// MARK: - Runtime identity

/// Where runner workloads execute: Tart macOS/Linux VMs, Apple's `container`
/// CLI, Docker, or the host itself.
public enum RuntimeID: String, Codable, Sendable, CaseIterable {
    case tart
    /// Apple's `container` CLI (github.com/apple/container): Linux runner
    /// workloads in per-container microVMs on Apple silicon. An alternative
    /// to the Docker runtime for Linux jobs — no daemon, no shared VM.
    case appleContainer
    case docker
    case host
}

/// Whether a provisioned instance is still alive, as its runtime sees it.
public enum InstanceState: Sendable, Equatable {
    /// Up and executing.
    case running
    /// Exists but is not executing (a halted VM or container).
    case stopped
    /// No longer exists (deleted out of band, or a `--rm` container that exited).
    case gone
}

/// Health of a runtime's prerequisites — same shape as `TartHealth`, so the
/// checklist renders it with existing machinery.
public enum RuntimeHealth: Equatable, Sendable {
    case ready
    case missing(tool: String, fix: String)
    case broken(String)

    public var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

/// The routing context a runtime needs to provision and register a runner
/// for one repo: the fleet's config values, or the per-project image a record
/// was bound to.
public struct RepoRoute: Sendable, Equatable {
    public let repo: String
    public let image: String
    public let ephemeral: Bool
    let bootTimeout: Int
    /// Opt-in per project (`projects[].share_cache`): share the host
    /// toolchain cache into this route's runner VMs via virtiofs, so per-job
    /// installs (`npm ci`, `mise install`, `fvm install`, `dotnet restore`)
    /// hit warm cache. Best-effort — see `ToolchainCacheMount`.
    let cacheMount: Bool
    /// The toolchains baked into `image` (its cache envs are exported in the
    /// registration script when `cacheMount` is on). nil = none baked.
    let toolchains: KinhinConfig.ToolchainsConfig?
    /// The project image key scoping the cache share (nil = the whole cache).
    let cacheScope: String?
    /// `runner_user_sudo`: in a guest with several runners, each runner user (`kinhin-rN`) gets passwordless sudo.
    /// Off by default: job users in shared guests have no sudo.
    let runnerUserSudo: Bool
    /// A Kinhin Relay run's network isolation and caches (`RelayRunPlan`); nil for every other instance.
    var relay: RelayRunPlan?
    /// `runner_sandbox`, never under `strict` (one job per instance there). See `RunnerBootstrap+Sandbox.swift`.
    let runnerSandbox: Bool
    /// How isolated this route's runners must be (`isolation:` resolved for the job's origin). `.standard` = the
    /// pre-isolation behaviour for trusted code.
    public let isolation: IsolationPolicy
    /// Its runner stays on this Mac and gets a fresh VM per step (`OutsideRunner`).
    let outsideRunner: Bool

    /// What the runner gets of the toolchain cache: nothing unless `cacheMount` asks and the policy allows.
    var cacheAccess: CacheAccess { cacheMount ? isolation.cache : .off }

    public init(
        repo: String, image: String, ephemeral: Bool, bootTimeout: Int, cacheMount: Bool = false,
        toolchains: KinhinConfig.ToolchainsConfig? = nil, cacheScope: String? = nil, runnerUserSudo: Bool = false,
        runnerSandbox: Bool = false, isolation: IsolationPolicy = .standard, outsideRunner: Bool = false
    ) {
        self.outsideRunner = outsideRunner
        self.isolation = isolation
        self.repo = repo
        self.image = image
        self.ephemeral = ephemeral
        self.bootTimeout = bootTimeout
        self.cacheMount = cacheMount
        self.toolchains = toolchains
        self.cacheScope = cacheScope
        self.runnerUserSudo = runnerUserSudo
        self.runnerSandbox = runnerSandbox
    }

    /// The route for a runner: the fleet's base image, or the derived
    /// per-project `image` (baked with `toolchains`) its record was bound to.
    public static func from(
        config: KinhinConfig, image: String? = nil, toolchains: KinhinConfig.ToolchainsConfig? = nil,
        cacheMount: Bool = false, cacheScope: String? = nil, isolation: IsolationPolicy = .standard,
        ephemeral: Bool? = nil, outsideRunner: Bool = false
    ) -> RepoRoute {
        let sandbox = config.runnerSandbox == true && isolation.mode != .strict
        return RepoRoute(
            repo: config.repo,
            image: image ?? config.image,
            ephemeral: ephemeral ?? config.vm.ephemeral,
            bootTimeout: config.vmBootTimeout,
            cacheMount: cacheMount,
            toolchains: toolchains,
            cacheScope: cacheScope,
            runnerUserSudo: config.runnerUserSudo == true && isolation.runnerUserSudo && !sandbox,
            runnerSandbox: sandbox,
            isolation: isolation,
            outsideRunner: outsideRunner
        )
    }
}

// MARK: - Protocol

/// The execution runtime behind the fleet: how workloads are provisioned,
/// how the runner agent is injected, how job completion is watched, and how
/// instances are torn down. Mirrors the engine's lifecycle seams one-to-one
/// so the engine stays runtime-agnostic. Forge (who hands us jobs) and
/// Runtime (where jobs execute) are orthogonal axes.
public protocol Runtime: Sendable {
    var id: RuntimeID { get }

    /// Prerequisite probe (checklist/doctor).
    func health() async -> RuntimeHealth

    /// Provision a fresh runner instance with the given id (clone + boot for
    /// VM runtimes; container start; nothing for host). Must be idempotent
    /// for an id that already exists (recovery path).
    func provision(id: String, route: RepoRoute) async throws

    /// Wait for a provisioned instance to become ready for registration.
    /// Runtimes reachable over a network return the address the registration
    /// transport dials (Tart: the VM's IP for SSH); exec-transport runtimes
    /// (apple container, docker, host) return nil — registration goes
    /// through `execRegistration` with no address.
    func awaitReady(id: String, timeout: TimeInterval) async throws -> String?

    /// Never connect to `id` without verifying it (`isolation: strict`). Said again for an instance an earlier process
    /// provisioned, before anything runs in it. The default does nothing: only Tart guests are reached over a network.
    func requireVerifiedConnections(to id: String)

    /// Execute the registration script inside the instance. Runtimes whose
    /// `awaitReady` returned an address dial it (SSH); the rest exec locally
    /// inside the instance (container/docker exec).
    func execRegistration(_ id: String, ip: String?, _ script: String, timeout: TimeInterval) async throws
        -> ShellResult

    /// Runs `script` inside the instance over the same transport as `execRegistration`, handing its
    /// stdout to `onOutput` as it is written, until the script ends or the task is cancelled. Powers
    /// the live step output (`streamStepLogs`). The default throws `StepLogStreamError.unsupported`:
    /// a runtime without it just has no live output, and the forge's log is used instead.
    func streamExec(
        _ id: String, ip: String?, _ script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws

    /// Ids of this runtime's existing instances — the recovery/adopt path
    /// enumerates every configured runtime through this (no per-runtime
    /// branch in the engine). Throws when the runtime can't be asked: a
    /// failed listing must never read as "no instances".
    func existingInstanceIDs() async throws -> [String]

    /// Whether the instance is running, stopped or gone. Throws when the
    /// runtime can't be asked: a failed query must never read as "gone". The
    /// default answers from `existingInstanceIDs()` (present = running), which
    /// is the best a runtime without a finer signal can say.
    func state(id: String) async throws -> InstanceState

    /// The states of several instances from one listing (a sweep over many
    /// records must not list once per record). Throws when the runtime can't
    /// be asked, like `state(id:)`. The default answers from one
    /// `existingInstanceIDs()` (present = running).
    func states(of ids: [String]) async throws -> [String: InstanceState]

    /// The bootstrap script that turns the provisioned instance into N
    /// registered runners. The engine executes it inside the instance.
    /// `token` is the shared registration token; `runnerTokens` holds the
    /// per-runner credentials of `perRunner` forges (GitLab), keyed by runner
    /// name. `labels` overrides the forge's default label set for the GitHub
    /// branch — the pool's labels in mixed fleets.
    func registrationScript(
        forge: Forge, token: String, runnerTokens: [String: String], name: String,
        runnerCount: Int, route: RepoRoute, labels: [String]?
    ) async throws -> String

    /// Stop and remove the instance. Must be idempotent: an instance that is
    /// already gone is success. Throws when it could not be removed, so the
    /// engine keeps the record (and retries) instead of leaking the instance.
    func teardown(id: String) async throws
}

extension Runtime {
    public func requireVerifiedConnections(to id: String) {}

    func state(id: String) async throws -> InstanceState {
        try await existingInstanceIDs().contains(id) ? .running : .gone
    }

    public func states(of ids: [String]) async throws -> [String: InstanceState] {
        let present = Set(try await existingInstanceIDs())
        return Dictionary(ids.map { ($0, present.contains($0) ? InstanceState.running : .gone) }) { first, _ in first }
    }

    /// Shared-token registration (every forge but GitLab).
    func registrationScript(
        forge: Forge, token: String, name: String,
        runnerCount: Int, route: RepoRoute, labels: [String]?
    ) async throws -> String {
        try await registrationScript(
            forge: forge, token: token, runnerTokens: [:], name: name, runnerCount: runnerCount, route: route,
            labels: labels)
    }
}
