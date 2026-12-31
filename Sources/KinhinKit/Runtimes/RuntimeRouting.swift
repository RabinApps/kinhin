import Foundation

// MARK: - Runtime pools

/// One label pool: a runtime whose runners register with distinct labels so
/// workflows route per job via `runs-on:`. Pools are built from the config
/// (`runtimes:` section when present, or the legacy single-fleet defaults).
struct RuntimePool: Sendable, Equatable {
    /// The execution runtime backing this pool.
    let runtime: RuntimeID
    /// Labels the pool's runners register with (fleet labels + runtime marker).
    let labels: [String]

    init(runtime: RuntimeID, labels: [String]) {
        self.runtime = runtime
        self.labels = labels
    }

    /// The fleet's default label set for this runtime: the config labels
    /// plus the runtime's marker ("kinhin-container" for Apple containers,
    /// "kinhin-docker" for Docker slots). Linux guest runtimes have the
    /// `macos` fleet label stripped by default (see `servesMacOS`); pass
    /// `inheritingFleetLabels: false` for replace-not-add — the pool's base
    /// labels come from `labels:`-style config of that runtime alone.
    /// `dockerPlatform` and `containerPlatform` are the architectures of the
    /// Docker and Apple container runners: an amd64 one registers with `x64`.
    static func labelsFor(
        _ runtime: RuntimeID, fleetLabels: [String], containerExtra: [String]? = nil,
        dockerPlatform: LinuxPlatform = .native, containerPlatform: LinuxPlatform = .native,
        inheritingFleetLabels: Bool = true
    ) -> [String] {
        // The fleet's `macos` OS label names the macOS runners' guests; Linux
        // guest runtimes must never advertise it, or macOS jobs would land there.
        // Replace-not-add drops the fleet's labels but keeps the platform's
        // architecture label: a Docker slot runs an arm64 or x64 guest,
        // whichever `arch` the Docker VM has, and `runs-on: […, arm64]`
        // workflows route by that label like the fleet's own runners do.
        let base =
            !inheritingFleetLabels
            ? (runtime == .docker ? [dockerPlatform.runnerLabel] : [])
            : servesMacOS(runtime)
                ? fleetLabels
                : fleetLabels.filter { $0.lowercased() != "macos" }
        var labels = base
        // The pool's own `labels:`-style extras come first (replace-not-add is
        // "own labels plus the marker"), then the exclusive marker appended
        // when missing. The amd64 swap runs last: an emulated-x64 Docker or
        // Apple container pool must not advertise the fleet's native `arm64`
        // label, so it is dropped and `x64` appended when absent — after the
        // marker, like any other post-fleet addition.
        if runtime == .appleContainer {
            for extra in containerExtra ?? [] where !labels.contains(extra) {
                labels.append(extra)
            }
        }
        if let marker = exclusiveMarker(for: runtime) {
            if !labels.contains(marker) { labels.append(marker) }
        }
        let platform: LinuxPlatform =
            switch runtime {
            case .docker: dockerPlatform
            case .appleContainer: containerPlatform
            default: .native
            }
        if platform == .amd64 {
            labels.removeAll { $0.lowercased() == LinuxPlatform.arm64.runnerLabel }
            if !labels.contains(where: { $0.lowercased() == platform.runnerLabel }) {
                labels.append(platform.runnerLabel)
            }
        }
        return labels
    }

    /// The exclusive `runs-on:` marker a pool registers with, enabling
    /// per-workflow opt-in without a config route. nil for runtimes that
    /// serve the fleet's default labels (tart). Host mode always marks:
    /// only explicitly opted-in workflows may run unisolated on the Mac.
    static func exclusiveMarker(for runtime: RuntimeID) -> String? {
        switch runtime {
        case .appleContainer: return "kinhin-container"
        case .docker: return "kinhin-docker"
        case .host: return "kinhin-host"
        default: return nil
        }
    }

    /// Whether the runtime's pool advertises the fleet's `macos` OS label.
    /// Only runtimes whose guests are macOS keep it (tart, host); apple
    /// containers and Docker slots run Linux guests, so carrying `macos`
    /// would attract macOS jobs they cannot run. Applied by `labelsFor` to
    /// the inherited fleet labels — the same rule `macosOnlyLabel` enforces
    /// for a Linux tart VM's pool.
    static func servesMacOS(_ runtime: RuntimeID) -> Bool {
        switch runtime {
        case .appleContainer, .docker: return false
        default: return true
        }
    }
}

/// Resolves a queued job to the pool that should serve it. Precedence:
/// 0. The forge's own choice (`ForgeJob.runtimeHint`, scale-set jobs).
/// 1. Workflow route (`owner/name@Workflow`) — most specific.
/// 2. Repo route (`owner/name`).
/// 3. Label capability: a job whose labels include a pool's exclusive
///    marker ("kinhin-container", or a named container pool's
///    "kinhin-container-<name>") routes to that pool even without a config
///    route (per-workflow `runs-on:` opt-in).
/// 4. Architecture: an `x64` job goes to a runtime whose runners have that label.
/// 5. Image label: a job that asks for a Tart image's label goes to Tart when the default runtime's runners could
///    never take it (`RuntimeConfigModel.needsTartImage`).
/// 6. The default runtime for unmatched jobs.
enum RuntimeRouter {
    struct Decision: Sendable, Equatable {
        let pool: RuntimePool
        /// How the pool was chosen (for logs and tests).
        let via: String

        init(pool: RuntimePool, via: String) {
            self.pool = pool
            self.via = via
        }
    }

    /// Extract "owner/name" from a job's repository field (nil-safe).
    static func repoKey(_ repo: String?) -> String? {
        guard let repo, !repo.isEmpty else { return nil }
        return repo
    }

    /// Extract the workflow name from a job. GitHub's queued-jobs search
    /// returns job names as "workflow / job"; the workflow portion is the
    /// leading segment. Jobs without a separator use the full name.
    static func workflowKey(from job: ForgeJob) -> String? {
        guard !job.name.isEmpty else { return nil }
        if let sep = job.name.range(of: " / ") {
            return String(job.name[..<sep.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        return job.name
    }

    /// The workflow name portion of a route pattern, if any.
    static func workflow(of pattern: String) -> String? {
        guard pattern.contains("@"), !pattern.hasSuffix("@") else { return nil }
        return String(pattern.split(separator: "@", maxSplits: 1).last ?? "")
    }

    /// The repo portion of a route pattern ("owner/name@Workflow" → "owner/name").
    static func repoPattern(of pattern: String) -> String {
        String(pattern.split(separator: "@", maxSplits: 1).first ?? "")
    }

    /// Route a queued job to a pool.
    static func assign(
        job: ForgeJob, config: RuntimeConfigModel, defaultPool: RuntimePool, pools: [RuntimeID: RuntimePool]
    ) -> Decision {
        // 0. The forge already chose (scale-set jobs: the set the workflow named).
        if let hint = job.runtimeHint, let pool = pools[hint] {
            return Decision(pool: pool, via: "scale-set:\(hint.rawValue)")
        }
        let repo = repoKey(job.repository)

        // 1 & 2. Workflow-then-repo route precedence. Repositories match whatever their case, as `projects:` and
        // `isolation:` do: forges report `Acme/API` for the repository a route calls `acme/api`.
        if let repo {
            // Workflow routes first ("owner/name@Workflow"). GitHub job names
            // arrive as "Workflow / job", so the workflow key is the leading
            // segment; a plain name also matches by equality (case-insensitive).
            let workflowName = workflowKey(from: job)
            for route in config.routes {
                guard let routeWorkflow = workflow(of: route.pattern) else { continue }
                guard repoPattern(of: route.pattern).caseInsensitiveCompare(repo) == .orderedSame else { continue }
                if let workflowName,
                    workflowName.caseInsensitiveCompare(routeWorkflow) == .orderedSame
                {
                    if let pool = pools[route.runtime] {
                        return Decision(pool: pool, via: "workflow:\(route.pattern)")
                    }
                }
            }
            for route in config.routes where workflow(of: route.pattern) == nil {
                if repoPattern(of: route.pattern).caseInsensitiveCompare(repo) == .orderedSame {
                    if let pool = pools[route.runtime] {
                        return Decision(pool: pool, via: "repo:\(route.pattern)")
                    }
                }
            }
        }

        // 3. Label opt-in: jobs requesting a pool's exclusive marker go there
        // (kinhin-container for Apple containers, kinhin-docker for Docker).
        // A named container pool's own marker opts in to Apple containers too.
        if let pool = pools[.appleContainer], let named = config.containerPools.explicitPool(for: job.labels) {
            return Decision(pool: pool, via: "label:\(named.marker)")
        }
        for (runtimeID, pool) in pools.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            if let marker = RuntimePool.exclusiveMarker(for: runtimeID),
                pool.labels.contains(marker),
                Set(job.labels ?? []).contains(marker)
            {
                return Decision(pool: pool, via: "label:\(marker)")
            }
        }

        // 4. Architecture: a job that asks for x64 goes to the runtime whose
        // runners register with x64 (an amd64 Apple container pool, or Docker
        // on amd64) when the default runtime's do not; arm64-only runtimes
        // could never take it.
        let x64 = LinuxPlatform.amd64.runnerLabel
        if Set((job.labels ?? []).map { $0.lowercased() }).contains(x64), !defaultPool.servesX64(config: config) {
            for runtimeID in [RuntimeID.appleContainer, .docker] {
                if let pool = pools[runtimeID], pool.servesX64(config: config) {
                    return Decision(pool: pool, via: "label:\(x64)")
                }
            }
        }

        // 5. Image label: `runs-on: xcode` on a fleet whose default runtime is not Tart.
        if let tart = pools[.tart], config.needsTartImage(job.labels) {
            return Decision(pool: tart, via: "image-label")
        }

        // 6. Default.
        return Decision(pool: defaultPool, via: "default")
    }
}

/// The engine-facing routing model: pools by runtime id plus the config
/// routes, with demand bucketing and spawn selection. Public so the CLI can
/// pre-flight against exactly the table the engine routes with.
public struct RuntimeConfigModel: Sendable {
    let routes: [KinhinConfig.RuntimeConfig.Route]
    let pools: [RuntimeID: RuntimePool]
    let defaultRuntime: RuntimeID
    /// The named Apple container pools within the Apple container runtime (empty without `container.pools:`, or
    /// without an Apple container pool at all).
    let containerPools: ContainerPoolRouting
    /// The Tart images whose labels route a job (`KinhinConfig.effectiveImages`), and the name of the base one.
    private(set) var images: [KinhinConfig.ImageConfig] = []
    private(set) var baseImage = ""

    init(
        config: KinhinConfig.RuntimeConfig?, fleetLabels: [String], containerLabels: [String]? = nil,
        containerConfigured: Bool = false, dockerConfigured: Bool = false, dockerPlatform: LinuxPlatform = .native,
        containerPlatform: LinuxPlatform = .native, containerInheritsFleetLabels: Bool? = nil,
        dockerInheritsFleetLabels: Bool? = nil, hostConfigured: Bool = false,
        containerPools: [KinhinConfig.ContainerConfig.Pool] = [], tartEnabled: Bool = true
    ) {
        if let config {
            // Explicit routing: tart is always available (macOS workloads),
            // containers and Docker slots join when configured. The default
            // runtime comes from the config.
            self.routes = config.routes
            self.defaultRuntime = config.defaultRuntime
            var pools: [RuntimeID: RuntimePool] = [:]
            // A disabled pool is simply absent: every router step already skips a runtime with no pool.
            if tartEnabled {
                pools[.tart] = RuntimePool(
                    runtime: .tart, labels: RuntimePool.labelsFor(.tart, fleetLabels: fleetLabels))
            }
            if containerConfigured {
                pools[.appleContainer] = RuntimePool(
                    runtime: .appleContainer,
                    labels: RuntimePool.labelsFor(
                        .appleContainer, fleetLabels: fleetLabels, containerExtra: containerLabels,
                        containerPlatform: containerPlatform,
                        inheritingFleetLabels: containerInheritsFleetLabels ?? true)
                )
            }
            if dockerConfigured {
                pools[.docker] = RuntimePool(
                    runtime: .docker,
                    labels: RuntimePool.labelsFor(
                        .docker, fleetLabels: fleetLabels, dockerPlatform: dockerPlatform,
                        inheritingFleetLabels: dockerInheritsFleetLabels ?? true)
                )
            }
            if hostConfigured {
                pools[.host] = RuntimePool(
                    runtime: .host, labels: RuntimePool.labelsFor(.host, fleetLabels: fleetLabels))
            }
            self.pools = pools
            self.containerPools =
                containerConfigured ? ContainerPoolRouting(pools: containerPools, fleetLabels: fleetLabels) : .none
        } else {
            // No routing config: the fleet is a single pool on its primary
            // runtime — containers when configured (the established Linux
            // path), else Docker slots, else tart. Exactly the pre-routing
            // behavior when only tart/container exist.
            let primary: RuntimeID = containerConfigured ? .appleContainer : (dockerConfigured ? .docker : .tart)
            self.routes = []
            self.defaultRuntime = primary
            self.pools = [
                primary: RuntimePool(
                    runtime: primary,
                    labels: RuntimePool.labelsFor(
                        primary, fleetLabels: fleetLabels, containerExtra: containerLabels,
                        dockerPlatform: dockerPlatform, containerPlatform: containerPlatform)
                )
            ]
            self.containerPools =
                primary == .appleContainer
                ? ContainerPoolRouting(pools: containerPools, fleetLabels: fleetLabels, honoursFleetLabels: false)
                : .none
        }
    }

    /// Bucket queued jobs into per-pool demand counts.
    func demandByPool(for jobs: [ForgeJob], forgeID: ForgeID) -> [RuntimeID: Int] {
        var counts: [RuntimeID: Int] = [:]
        let defaultPool = pools[defaultRuntime] ?? RuntimePool(runtime: .tart, labels: [])
        for job in jobs {
            let decision = RuntimeRouter.assign(job: job, config: self, defaultPool: defaultPool, pools: pools)
            counts[decision.pool.runtime, default: 0] += 1
        }
        return counts
    }

    /// Queued Apple container jobs per named container pool (`ContainerPoolRouting`); empty without pools.
    func demandByContainerPool(for jobs: [ForgeJob]) -> [String: Int] {
        guard !containerPools.isEmpty else { return [:] }
        var counts: [String: Int] = [:]
        for job in jobs where runtime(for: job) == .appleContainer {
            if let pool = containerPools.pool(for: job.labels) { counts[pool.name, default: 0] += 1 }
        }
        return counts
    }

    /// Whether a job with `jobLabels` asks for a Tart image's label, that image's runners have every label it asks
    /// for, and no runner of the default runtime does. A forge gives a job only to a runner with all its labels, so
    /// such a job would wait for ever in the default runtime's queue.
    func needsTartImage(_ jobLabels: [String]?) -> Bool {
        guard defaultRuntime != .tart, let tart = pools[.tart], let jobLabels, !jobLabels.isEmpty else { return false }
        // A job no named image matches runs on the base image, whichever of its labels it names.
        guard
            let image = ImageRouting.image(for: jobLabels, in: images)
                ?? images.first(where: { $0.name == baseImage })
        else { return false }
        let requested = Set(jobLabels.map { $0.lowercased() })
        func serves(_ labels: [String]) -> Bool { requested.isSubset(of: labels.map { $0.lowercased() }) }
        guard !requested.isDisjoint(with: (image.advertisedLabels ?? []).map { $0.lowercased() }),
            serves(image.registeredLabels(onPool: tart.labels))
        else { return false }
        let named = defaultRuntime == .appleContainer ? containerPools.entries.map(\.labels) : []
        let served = named.isEmpty ? [pools[defaultRuntime]?.labels ?? []] : named
        return !served.contains(where: serves)
    }

    /// The runtime whose pool a queued job routes to.
    func runtime(for job: ForgeJob) -> RuntimeID {
        let defaultPool = pools[defaultRuntime] ?? RuntimePool(runtime: .tart, labels: [])
        return RuntimeRouter.assign(job: job, config: self, defaultPool: defaultPool, pools: pools).pool.runtime
    }

    /// True when the pool exists (its runtime is configured).
    func poolExists(_ runtime: RuntimeID) -> Bool {
        pools[runtime] != nil
    }
}

public extension RuntimeConfigModel {
    /// The labels the pool for `runtime` registers with under `config`, or nil
    /// when the fleet has no such pool. Built exactly as `FleetEngine` builds
    /// its table, so a pre-flight check (the CLI's `workflow route`) never
    /// disagrees with what the engine can actually serve.
    ///
    /// `host` is answered as if the route that opts it in already exists:
    /// the host pool joins the fleet only when a host route does, and callers
    /// gate that route on consent before asking.
    static func poolLabels(for runtime: RuntimeID, config: KinhinConfig) -> [String]? {
        // Host joins only through a consented route (gated before this call),
        // and a single-pool fleet never builds a host pool on its own — its
        // labels are the fleet labels plus the marker either way, exactly as
        // `RuntimePool.labelsFor` builds them once the route exists.
        if runtime == .host { return RuntimePool.labelsFor(.host, fleetLabels: config.labels) }
        return RuntimeConfigModel(config: config).pools[runtime]?.labels
    }

    /// The labels the runners of the named container pool `name` register with under `config`, or nil when the
    /// fleet has no Apple container pool, or no named pool `name`. Built from the engine's own table, like
    /// `poolLabels(for:config:)`.
    static func containerPoolLabels(named name: String, config: KinhinConfig) -> [String]? {
        RuntimeConfigModel(config: config).containerPools.entries.first { $0.name == name }?.labels
    }
}

extension RuntimeConfigModel {
    /// The routing table `config` describes. The engine's router, `kinhin workflow route` and the Runtimes pane all
    /// build their table here, so none of them can drop a section's setting (such as `fleet_labels: false`) that the
    /// others honour.
    init(config: KinhinConfig) {
        self.init(config: config, routing: config.runtimes)
    }

    /// The same, with `routing` in place of `config`'s `runtimes:` section (the Runtimes pane previews an edited one).
    init(config: KinhinConfig, routing: KinhinConfig.RuntimeConfig?) {
        self.init(
            config: routing,
            fleetLabels: config.labels,
            containerLabels: config.container?.advertisedLabels,
            // Every named pool off counts as no Apple container pool (an empty `pools` would mean the section itself).
            containerConfigured: !(config.container?.enabledPools.isEmpty ?? true),
            dockerConfigured: config.docker?.enabled ?? false,
            dockerPlatform: config.docker?.platform ?? .native,
            containerPlatform: config.container?.platform ?? .native,
            containerInheritsFleetLabels: config.container?.fleetLabels,
            dockerInheritsFleetLabels: config.docker?.fleetLabels,
            hostConfigured: routing?.routes.contains { $0.runtime == .host } ?? false,
            containerPools: config.container?.pools.filter(\.enabled) ?? [],
            tartEnabled: routing?.tartEnabled ?? true
        )
        images = config.effectiveImages()
        baseImage = config.image
    }
}

extension KinhinConfig.ImageConfig {
    /// The labels a Tart runner of this image registers with, before general names: `poolLabels` (the Tart pool's)
    /// plus the image's own. A Linux Tart VM must not advertise macOS-only fleet labels, or it would attract macOS
    /// jobs it cannot run. Only a curated Linux base can be reliably identified; custom names keep the fleet labels.
    /// The image's own labels are user config: they must not reintroduce what the Linux base took off.
    func registeredLabels(onPool poolLabels: [String]) -> [String] {
        var base = poolLabels
        var extra = labels ?? []
        if TartBaseImage.isLinux(baseImage) {
            base = base.filter { $0.lowercased() != "macos" }
            extra = extra.filter { $0.lowercased() != "macos" }
        }
        return base + extra.filter { label in !base.contains { $0.caseInsensitiveCompare(label) == .orderedSame } }
    }
}
