import Foundation

/// The healing fixes and probes that reach outside the engine: Homebrew,
/// the container system, image and cache pruning, setup checks. Injected so
/// engine tests never run Homebrew or touch the real cache; production
/// wiring passes `.live`.
public struct HealingHostActions: Sendable {
    var pruneToolchainCache: @Sendable (KinhinConfig) async throws -> String
    /// Prunes Tart's OCI pull cache by `tart_cache:`; the detail says what it did, or that the cache is not bounded.
    var pruneTartCache: @Sendable (KinhinConfig) async throws -> String
    var pruneImages: @Sendable (KinhinConfig, [VMRecord]) async throws -> String
    var startContainerSystem: @Sendable () async throws -> String
    var repairRuntime: @Sendable (RuntimeID) async throws -> String
    var repairTart: @Sendable (KinhinConfig) async throws -> String
    /// Whether this host meets what Tart's brew formula asks for; no repair is offered where it does not.
    var canInstallTart: @Sendable () -> Bool
    /// Whether Docker can be installed without the user's terminal: not on Linux, where it needs sudo.
    var canInstallDocker: @Sendable () -> Bool
    var tartHealth: @Sendable (KinhinConfig) async -> TartHealth
    var setupChecks: @Sendable (KinhinConfig) async -> [SetupCheckResult]
    /// Rebuilds the named image from its registry source (the image name; the primary `image:` included).
    var updateImage: @Sendable (KinhinConfig, String) async throws -> String

    init(
        pruneToolchainCache: @escaping @Sendable (KinhinConfig) async throws -> String,
        pruneTartCache: @escaping @Sendable (KinhinConfig) async throws -> String = { _ in
            throw EngineError.healingFailed("host fixes are off in this engine")
        },
        pruneImages: @escaping @Sendable (KinhinConfig, [VMRecord]) async throws -> String,
        startContainerSystem: @escaping @Sendable () async throws -> String,
        repairRuntime: @escaping @Sendable (RuntimeID) async throws -> String,
        repairTart: @escaping @Sendable (KinhinConfig) async throws -> String,
        canInstallTart: @escaping @Sendable () -> Bool = { true },
        canInstallDocker: @escaping @Sendable () -> Bool = { true },
        tartHealth: @escaping @Sendable (KinhinConfig) async -> TartHealth,
        setupChecks: @escaping @Sendable (KinhinConfig) async -> [SetupCheckResult],
        updateImage: @escaping @Sendable (KinhinConfig, String) async throws -> String = { _, _ in
            throw EngineError.healingFailed("host fixes are off in this engine")
        }
    ) {
        self.pruneToolchainCache = pruneToolchainCache
        self.pruneTartCache = pruneTartCache
        self.pruneImages = pruneImages
        self.startContainerSystem = startContainerSystem
        self.repairRuntime = repairRuntime
        self.repairTart = repairTart
        self.canInstallTart = canInstallTart
        self.canInstallDocker = canInstallDocker
        self.tartHealth = tartHealth
        self.setupChecks = setupChecks
        self.updateImage = updateImage
    }

    /// Does nothing outside the engine: every host fix fails with a clear
    /// message, tart reads healthy and there are no setup problems. The
    /// default for engines built without production wiring (tests).
    public static let inert = HealingHostActions(
        pruneToolchainCache: { _ in throw EngineError.healingFailed("host fixes are off in this engine") },
        pruneTartCache: { _ in throw EngineError.healingFailed("host fixes are off in this engine") },
        pruneImages: { _, _ in throw EngineError.healingFailed("host fixes are off in this engine") },
        startContainerSystem: { throw EngineError.healingFailed("host fixes are off in this engine") },
        repairRuntime: { _ in throw EngineError.healingFailed("host fixes are off in this engine") },
        repairTart: { _ in throw EngineError.healingFailed("host fixes are off in this engine") },
        tartHealth: { _ in .healthy },
        setupChecks: { _ in [] })

    /// The real thing, through the same code paths as `kinhin image prune`,
    /// `kinhin toolchains prune` and `kinhin setup repair`.
    public static let live = HealingHostActions(
        pruneToolchainCache: { config in
            let policy = ToolchainCachePolicy(from: config.toolchainCache)
            let report = await Task.detached(priority: .utility) {
                ToolchainCachePruner().prune(policy: policy)
            }.value
            let megabytes = report.freedBytes / 1_048_576
            return "freed \(megabytes) MB from \(report.entries.count) cache entr(ies)"
        },
        pruneTartCache: { config in try await pruneTartCacheFix(config: config) },
        pruneImages: { config, fleet in
            let inventory = try await ImageInventory.probe(config: config)
            let plan = ImagePrunePlan.plan(inventory: inventory, config: config, fleet: fleet)
            guard !plan.isEmpty else { return "no unused images to prune" }
            let tart: (any TartControlling)?
            do {
                tart = try TartController(configuredPath: config.tartPath)
            } catch {
                // No tart: the tart targets fail on their own; the other runtimes still prune.
                Log.warn("healing", "tart unavailable for the image prune: \(error.localizedDescription)")
                tart = nil
            }
            try await plan.execute(
                tart: tart, container: AppleContainerRuntime(),
                docker: DockerRuntime(image: config.docker?.image ?? "kinhin-ci-linux"))
            let gigabytes = plan.reclaimGB.map { " (up to ~\($0) GB allocated)" } ?? ""
            return "pruned \(plan.targets.count) unused image(s) or stale record(s)\(gigabytes)"
        },
        startContainerSystem: {
            try await AppleContainerRuntime.startSystem()
            return "container system started"
        },
        repairRuntime: { runtime in
            if runtime == .host {
                // The host runtime is a Mac's: its agents are the macOS ones.
                let installer = HostAgentInstaller(os: .macOS)
                guard !installer.isInstalled else { return "host runner agent already installed" }
                return "installed \(installer.installedSummary(try await installer.install()))"
            }
            let tool: InstallableTool
            switch runtime {
            case .tart: tool = .tart
            case .docker: tool = .docker
            case .appleContainer: tool = .appleContainer
            case .host: return "host runner agent already installed"
            }
            guard !tool.isInstalled else { return "\(tool.title) is already installed" }
            let option = try RuntimeInstaller.option(for: tool, method: nil, on: .current())
            try await RuntimeInstaller.install(option, tool: tool)
            return "installed \(tool.title) (\(option.title))"
        },
        repairTart: { config in
            do {
                try HostRequirements.ensureSupported(.tart, on: .current())
            } catch RuntimeInstallerError.unsupportedHost(let reason) {
                throw EngineError.healingFailed(reason)
            }
            let probe = TartHealthProbe(configuredPath: config.tartPath)
            let health = await probe.check()
            if health == .timedOut { throw EngineError.healingFailed(TartHealthProbe.timedOutDetail) }
            guard let repair = TartHealthProbe.repairs(for: health).first else {
                return "tart is healthy"
            }
            let shell = Shell()
            for command in repair.commands {
                guard let argv = RuntimeInstaller.resolve(command, brew: RuntimeInstaller.brewPath) else {
                    throw EngineError.healingFailed("\(command[0]) was not found")
                }
                let result = try await shell.run(argv, cwd: nil, timeout: 1800)
                guard result.succeeded else {
                    let output = result.stderr.isEmpty ? result.stdout : result.stderr
                    throw EngineError.healingFailed(
                        "\(command.joined(separator: " ")) failed: \(summarize(output))")
                }
            }
            return repair.title
        },
        canInstallTart: { HostRequirements.blockingReason(for: .tart, on: .current()) == nil },
        canInstallDocker: { HostOS.current == .macOS },
        tartHealth: { config in await TartHealthProbe(configuredPath: config.tartPath).check() },
        setupChecks: { config in await SetupStatusComputer(config: .loaded(config)).compute().checks },
        updateImage: { config, image in
            try await ImageBuildService.update(image, config: config)
            return "rebuilt \(image) from the latest version"
        })

    /// The `prune_tart_cache` fix. A prune the pull guard holds back did nothing, so it throws
    /// `EngineError.healingDeferred` and the agent gives the try back instead of journaling a success.
    static func pruneTartCacheFix(
        config: KinhinConfig, pullGuard: TartPullGuard = .live(), tart: (any TartControlling)? = nil
    ) async throws -> String {
        do {
            return try await TartCachePrune.run(config: config, pullGuard: pullGuard, tart: tart)
                ?? "Tart's cache is not bounded"
        } catch let deferred as TartCachePrune.Deferred {
            throw EngineError.healingDeferred(deferred.reason)
        }
    }
}
