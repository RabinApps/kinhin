import Foundation

// MARK: - Mode

/// How hard a job is walled off from the Mac and from other jobs (`isolation:` at the fleet, project or route level).
/// `strict` is the safe tier for code you do not trust; `shared` is today's behaviour (several runners may share a
/// guest); `off` is the explicit opt-out. The raw value of `off` is `none` in YAML; the Swift case is `off` so it can
/// never be confused with `Optional.none`.
public enum IsolationMode: String, Sendable, Equatable, CaseIterable, Codable {
    case strict
    case shared
    case off = "none"
}

// MARK: - Job origin

/// Who wrote the code a job runs: the input to the implicit isolation default.
public enum JobOrigin: String, Sendable, Equatable, CaseIterable {
    /// Same-repo code the forge vouches for.
    case trusted
    /// A pull or merge request from a fork.
    case fork
    /// The forge did not say where the code came from (treated like a fork).
    case unknown

    /// `Job.isFork` / `Job.forkKnown` as an origin (the same rule as `Job.isUntrusted`).
    public static func from(isFork: Bool, forkKnown: Bool) -> JobOrigin {
        if isFork { return .fork }
        return forkKnown ? .trusted : .unknown
    }
}

// MARK: - Cache access

/// What a runner may do with the host toolchain cache.
public enum CacheAccess: String, Sendable, Equatable {
    /// Not mounted at all.
    case off
    /// The shared cache is a read-only seed: the runner gets a private copy-on-write clone of it, and nothing it writes
    /// reaches the shared cache unless a `CachePromotionHook` says so (`ToolchainCacheLayers`).
    case seeded
    /// The shared cache itself, writable (the pre-isolation behaviour; only with `isolation: none`).
    case writable
}

// MARK: - Policy

/// The constraints one isolation mode puts on a runner. Small and `Sendable` on purpose: runtimes, the doctor and the
/// task sandbox all read the same value. A policy states limits, not settings: `maxRunnersPerVM` is a cap, `softnet`
/// means "required", and the configured values apply wherever the policy does not say otherwise.
public struct IsolationPolicy: Sendable, Equatable {
    /// The mode in force (the implicit default included).
    public let mode: IsolationMode
    /// True when a config key chose the mode; false when it came from the job's origin.
    public let explicit: Bool
    public let origin: JobOrigin
    /// Most runner processes one guest may serve; nil = whatever `runners_per_vm` says.
    public let maxRunnersPerVM: Int?
    /// Tart VMs must boot with `--net-softnet` whatever `tart_softnet` says.
    public let requiresSoftnet: Bool
    /// What the runner may do with the toolchain cache, when its project asks for one.
    public let cache: CacheAccess
    /// The guest's runner user may use passwordless `sudo`.
    public let runnerUserSudo: Bool
    /// The guest's runner user may join the `docker` group.
    public let dockerGroup: Bool
    /// Linux containers drop capabilities, run non-root and read-only where the image allows.
    public let hardenContainers: Bool

    public init(
        mode: IsolationMode, explicit: Bool, origin: JobOrigin, maxRunnersPerVM: Int?, requiresSoftnet: Bool,
        cache: CacheAccess, runnerUserSudo: Bool, dockerGroup: Bool, hardenContainers: Bool
    ) {
        self.mode = mode
        self.explicit = explicit
        self.origin = origin
        self.maxRunnersPerVM = maxRunnersPerVM
        self.requiresSoftnet = requiresSoftnet
        self.cache = cache
        self.runnerUserSudo = runnerUserSudo
        self.dockerGroup = dockerGroup
        self.hardenContainers = hardenContainers
    }

    /// The policy for `mode`; `explicit` says whether the user chose it.
    /// `strictRunnersPerVM` is how many runners a `strict` guest hosts (`runners_per_vm` after
    /// `KinhinConfig.strictRunnersPerVMInForce`): 1 keeps the VM boundary around every job, more share a VM as
    /// separate guest users. It plays no part in the other modes.
    public static func make(
        _ mode: IsolationMode, explicit: Bool, origin: JobOrigin = .trusted, strictRunnersPerVM: Int = 1
    ) -> IsolationPolicy {
        switch mode {
        case .strict:
            return IsolationPolicy(
                mode: .strict, explicit: explicit, origin: origin, maxRunnersPerVM: max(1, strictRunnersPerVM),
                requiresSoftnet: true,
                cache: .off, runnerUserSudo: false, dockerGroup: false, hardenContainers: true)
        case .shared:
            return IsolationPolicy(
                mode: .shared, explicit: explicit, origin: origin, maxRunnersPerVM: nil, requiresSoftnet: false,
                cache: .seeded, runnerUserSudo: true, dockerGroup: true, hardenContainers: false)
        case .off:
            return IsolationPolicy(
                mode: .off, explicit: explicit, origin: origin, maxRunnersPerVM: nil, requiresSoftnet: false,
                cache: .writable, runnerUserSudo: true, dockerGroup: true, hardenContainers: false)
        }
    }

    /// This policy for an instance that already boots behind Softnet: booting it again keeps it there.
    func requiringSoftnet() -> IsolationPolicy {
        IsolationPolicy(
            mode: mode, explicit: explicit, origin: origin, maxRunnersPerVM: maxRunnersPerVM, requiresSoftnet: true,
            cache: cache, runnerUserSudo: runnerUserSudo, dockerGroup: dockerGroup, hardenContainers: hardenContainers)
    }

    /// What a route gets when nobody resolved a policy: trusted code, `shared` behaviour.
    public static let standard = make(.shared, explicit: false)

    /// The runners one guest hosts: the configured figure, except that `strict` allows only as many as it was made
    /// with (`strictRunnersPerVM`).
    public func effectiveRunnersPerVM(_ configured: Int) -> Int {
        mode == .strict ? max(1, min(configured, maxRunnersPerVM ?? 1)) : configured
    }

    /// Whether this policy puts several runners, each its own guest user, in one `strict` guest.
    public var sharesStrictGuest: Bool { mode == .strict && (maxRunnersPerVM ?? 1) > 1 }

    /// Whether VMs must boot behind Softnet, given the fleet's `tart_softnet`.
    public func effectiveSoftnet(_ configured: Bool?) -> Bool { requiresSoftnet || configured == true }
}

// MARK: - Resolver

/// Picks the isolation policy for a job: an explicit mode wins (route, then project, then fleet); without one, fork PRs
/// and jobs of unknown origin get `strict` and trusted jobs keep today's behaviour (`shared`).
public enum IsolationResolver {
    public static func policy(explicit: IsolationMode?, origin: JobOrigin) -> IsolationPolicy {
        if let explicit { return .make(explicit, explicit: true, origin: origin) }
        return .make(origin == .trusted ? .shared : .strict, explicit: false, origin: origin)
    }
}

extension KinhinConfig {
    /// The mode the config spells out for `repository` (and `workflow`, for a workflow route): the matching route,
    /// else the matching project, else the fleet-level `isolation:`. nil when none of them says.
    public func configuredIsolation(repository: String?, workflow: String? = nil) -> IsolationMode? {
        guard let repository else { return isolation }
        return repositoryIsolation(repository: repository, workflow: workflow) ?? isolation
    }

    /// `configuredIsolation` without the fleet-level fallback: only a route or project that names `repository`.
    func repositoryIsolation(repository: String, workflow: String? = nil) -> IsolationMode? {
        if let route = isolationRoute(for: repository, workflow: workflow), let mode = route.isolation { return mode }
        if let project = ProjectToolchainResolver.project(for: repository, in: projects), let mode = project.isolation {
            return mode
        }
        return nil
    }

    /// The policy for a job of `repository` with the given origin.
    public func isolationPolicy(repository: String?, workflow: String? = nil, origin: JobOrigin) -> IsolationPolicy {
        IsolationResolver.policy(
            explicit: configuredIsolation(repository: repository, workflow: workflow), origin: origin)
    }

    /// The route that names the repository (workflow routes first, like runtime routing), nil when none does.
    private func isolationRoute(for repository: String, workflow: String?) -> RuntimeConfig.Route? {
        let routes = runtimes?.routes ?? []
        let key = repository.lowercased()
        if let workflow {
            let full = "\(key)@\(workflow.lowercased())"
            if let hit = routes.first(where: { $0.pattern.lowercased() == full }) { return hit }
        }
        return routes.first { $0.pattern.lowercased() == key }
    }
}

// MARK: - Forges

extension AccountConfig {
    /// Whether this account's runners may share a `strict` guest (`runners_per_vm` above 1): they must each run as their
    /// own guest user (`ForgeID.hasPerRunnerUsers`), take one job and be registered up front. GitHub scale sets are
    /// out (GitHub does not hand a second job to another idle runner of one VM), and so are GitLab (whose runner token
    /// is revoked and retired per single runner) and Buildkite (one job acquisition per instance).
    public var supportsStrictSharedGuest: Bool {
        switch forge {
        case .github: return !isScaleSet
        case .gitea, .forgejo: return true
        case .gitlab, .buildkite, .azuredevops, .bitbucket, .kinhinRelay: return false
        }
    }
}

extension KinhinConfig {
    /// Accounts that keep `strict` at one runner per VM whatever `runners_per_vm` says.
    public var accountsHoldingStrictToOneRunner: [AccountConfig] {
        accounts.filter { !$0.supportsStrictSharedGuest }
    }

    /// `runners_per_vm` where `strict` can apply it: one figure serves the whole scale plan, so one account that cannot
    /// share a guest holds every `strict` guest to one runner.
    public var strictRunnersPerVMInForce: Int {
        accountsHoldingStrictToOneRunner.isEmpty ? max(1, runnersPerVM) : 1
    }
}

extension ForgeID {
    /// Whether kinhin keeps the runner processes of a shared guest apart. Every forge gives each runner its own OS
    /// user, but Bitbucket's OAuth secret is a process argument its siblings can read, so `runners_per_vm > 1` there
    /// still shares credentials (`IsolationValidation`).
    public var hasPerRunnerUsers: Bool {
        switch self {
        case .github, .gitea, .forgejo, .gitlab, .buildkite, .azuredevops: return true
        // A Kinhin Relay instance hosts one runner (one pushed job), so there is no sibling to keep it from.
        case .kinhinRelay: return true
        case .bitbucket: return false
        }
    }
}
