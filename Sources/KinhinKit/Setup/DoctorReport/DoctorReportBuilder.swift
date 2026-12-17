import Foundation
import Synchronization

/// Builds the merged DoctorReport. Every probe is injectable: pass a fixture
/// to substitute it (tests), or leave nil to probe the real machine (the CLI).
/// The checklist half is delegated to `SetupStatusComputer` and the auth half
/// to `AuthStatusReporter`, so the JSON document can never drift from the
/// human surfaces it mirrors.
public struct DoctorReportBuilder: Sendable {
    let host: HostResources?
    /// The OS the report is rendered for (fixture). nil reads the real machine.
    let hostOS: HostOS?
    let clt: CLTState?
    let tartHealth: TartHealth?
    let tartList: [TartVM]?
    let config: ConfigScenario
    /// Stands in for the Keychain (`.live` passes `KeychainTokenStore.load`).
    let authLoad: @Sendable (ForgeID) throws -> String?
    /// Same, for the named `accounts:` entries.
    let accountLoad: @Sendable (ForgeID, String) throws -> String?
    let containerHealth: RuntimeHealth?
    /// The container listing itself (names *and* sizes) — the one fixture
    /// for that probe, so tests can exercise the disk-usage breakdown.
    let containerImages: ImageInventory.RuntimeImages?
    let dockerHealth: RuntimeHealth?
    /// The docker listing, same shape as `containerImages`.
    let dockerImages: ImageInventory.RuntimeImages?
    let hostHealth: RuntimeHealth?
    /// The sandbox prerequisites (fixture). nil probes them when the config would use the sandbox, but only when the
    /// host health is live too, so a test that injects the health never runs `node`.
    let sandboxChecks: [SandboxRequirements.Check]?
    /// The sandbox user's state (fixture). nil probes it, under the same condition as `sandboxChecks`.
    let sandboxUserStatus: SandboxUserStatus?
    /// Whether the docker CLI is installed (fixture). nil infers it from an
    /// injected `dockerHealth`, else looks it up on PATH.
    let dockerInstalled: Bool?
    /// macOS version the host requirements are judged against (fixture).
    let osVersion: OperatingSystemVersion?
    /// Whether the `softnet` binary is installed (fixture). nil looks it up on PATH.
    let softnetInstalled: Bool?
    /// Where the daemon records an unpinned guest SSH host key (tests point it elsewhere).
    let hostKeyMarker: URL?
    let oneJobDirectory: URL?
    /// Whether this host keeps tokens in a plain file (fixture). nil asks the real token file; always false where the
    /// Keychain holds the tokens.
    let tokenFileIsPlain: Bool?
    /// The fleet's runner VM records; nil reads the live store — the same
    /// read `kinhin image list` makes. The prune suggestion needs them so an
    /// image a runner is on is never counted as wastable.
    let fleet: [VMRecord]?
    /// The Docker Hub cache's state (fixture). nil reads it live, but only
    /// when the container health is live too, so a test that injects the
    /// health never asks the real `container` CLI.
    let registryCache: DoctorReport.RegistryCacheStatus?
    /// The `container` install source and signature (fixture). nil probes it live, but only when the container
    /// health is live too, so a test that injects the health never runs `codesign`.
    let containerInstall: AppleContainerInstall?
    /// The container kernel and the Docker versions (fixtures). nil probes each live, but only when that runtime's
    /// health is live too, so a test that injects the health never runs the real CLI.
    let containerKernel: AppleContainerKernel?
    let dockerVersions: DockerVersions?
    /// The derived-image index; nil reads the live store. Records classify
    /// configured-derived tart images (never prunable) and mark stale index
    /// entries — again, the `image list` read.
    let projectRecords: [ProjectImageRecord]?
    /// What each image was baked with; nil reads the live store.
    let bakedRecords: [BakedImageRecord]?
    /// `kinhin doctor --check-tokens`: probe every configured account's token
    /// against its forge (network). Off by default, so doctor stays offline.
    public var checkTokens: Bool
    /// Whether the sandbox users' check runs `sudo -n` for each of them. The app turns it off: it never runs `sudo`.
    public var checksSandboxSudo = true
    /// The install row's probe (`InstallSection.probe` for the CLI). nil leaves the row out, and the report offline.
    public var installProbe: (@Sendable () async -> DoctorReport.InstallSection?)?
    /// The per-account token probe (`TokenHealthCheck.account` live); tests
    /// substitute a fixture.
    let tokenCheck: @Sendable (AccountConfig, String) async -> TokenHealthCheck.Report
    /// Whether the alert webhook's Keychain token is stored (`KeychainTokenStore` live); tests substitute a fixture.
    let alertsTokenStored: @Sendable (String) throws -> Bool
    /// The storage preflight (live `statfs`); tests substitute fixture volumes.
    let storagePreflight: StoragePreflight

    public init(
        host: HostResources? = nil,
        hostOS: HostOS? = nil,
        clt: CLTState? = nil,
        tartHealth: TartHealth? = nil,
        tartList: [TartVM]? = nil,
        config: ConfigScenario = .live,
        authLoad: @escaping @Sendable (ForgeID) throws -> String? = { try KeychainTokenStore.load(forge: $0) },
        accountLoad: @escaping @Sendable (ForgeID, String) throws -> String? = {
            try KeychainTokenStore.load(forge: $0, name: $1)
        },
        containerHealth: RuntimeHealth? = nil,
        containerImages: ImageInventory.RuntimeImages? = nil,
        dockerHealth: RuntimeHealth? = nil,
        dockerImages: ImageInventory.RuntimeImages? = nil,
        hostHealth: RuntimeHealth? = nil,
        sandboxChecks: [SandboxRequirements.Check]? = nil,
        sandboxUserStatus: SandboxUserStatus? = nil,
        dockerInstalled: Bool? = nil,
        osVersion: OperatingSystemVersion? = nil,
        softnetInstalled: Bool? = nil,
        hostKeyMarker: URL? = nil,
        oneJobDirectory: URL? = nil,
        tokenFileIsPlain: Bool? = nil,
        checkTokens: Bool = false,
        tokenCheck: @escaping @Sendable (AccountConfig, String) async -> TokenHealthCheck.Report = {
            await TokenHealthCheck.account($0, token: $1)
        },
        fleet: [VMRecord]? = nil,
        projectRecords: [ProjectImageRecord]? = nil,
        bakedRecords: [BakedImageRecord]? = nil,
        registryCache: DoctorReport.RegistryCacheStatus? = nil,
        containerInstall: AppleContainerInstall? = nil,
        containerKernel: AppleContainerKernel? = nil,
        dockerVersions: DockerVersions? = nil,
        alertsTokenStored: @escaping @Sendable (String) throws -> Bool = {
            try KeychainTokenStore.alertsTokenStored(account: $0)
        },
        storagePreflight: StoragePreflight = .live
    ) {
        self.storagePreflight = storagePreflight
        self.alertsTokenStored = alertsTokenStored
        self.host = host
        self.clt = clt
        self.tartHealth = tartHealth
        self.tartList = tartList
        self.config = config
        self.authLoad = authLoad
        self.accountLoad = accountLoad
        self.containerHealth = containerHealth
        self.containerImages = containerImages
        self.dockerHealth = dockerHealth
        self.dockerImages = dockerImages
        self.hostHealth = hostHealth
        self.sandboxChecks = sandboxChecks
        self.sandboxUserStatus = sandboxUserStatus
        self.dockerInstalled = dockerInstalled
        self.osVersion = osVersion
        self.hostOS = hostOS
        self.softnetInstalled = softnetInstalled
        self.hostKeyMarker = hostKeyMarker
        self.oneJobDirectory = oneJobDirectory
        self.tokenFileIsPlain = tokenFileIsPlain
        self.checkTokens = checkTokens
        self.tokenCheck = tokenCheck
        self.fleet = fleet
        self.projectRecords = projectRecords
        self.bakedRecords = bakedRecords
        self.registryCache = registryCache
        self.containerInstall = containerInstall
        self.containerKernel = containerKernel
        self.dockerVersions = dockerVersions
    }

    /// Memoizes a Keychain read so the checklist and the auth report share one
    /// read per token (a Keychain read can prompt and is not free).
    private final class TokenReads: Sendable {
        private let cache = Mutex<[String: Result<String?, Error>]>([:])

        func read(_ key: String, _ load: () throws -> String?) throws -> String? {
            if let hit = cache.withLock({ $0[key] }) { return try hit.get() }
            let result = Result { try load() }
            cache.withLock { $0[key] = result }
            return try result.get()
        }
    }

    public func build() async -> DoctorReport {
        let resolvedHost = host ?? ResourceProbe().snapshot()

        // The tart probe must honor the config's tart_path override, exactly
        // like the checklist does — the scenario is resolved through the same
        // shared code, so doctor and checklist can never disagree.
        let facts = HostFacts(
            resources: resolvedHost, os: hostOS ?? HostOS.current,
            osVersion: osVersion ?? ProcessInfo.processInfo.operatingSystemVersion)
        let evaluation = SetupStatusComputer.resolve(config, host: facts)
        // Immutable: the probes below capture it in concurrent `async let`s.
        let parsed: KinhinConfig?
        if case .parsed(let cfg) = evaluation {
            parsed = cfg
        } else {
            parsed = nil
        }

        // Every probe runs once, here, and its answer is handed to the
        // checklist and reused by the sections below (they used to probe the
        // same things again). Independent probes start together.
        let injectedCLT = clt
        let injectedTart = tartHealth
        let tartPath = parsed?.tartPath
        let wantsContainer = parsed?.activeContainer != nil
        let wantsDocker = parsed?.activeDocker != nil
        let wantsHost = parsed?.hostRoutesConfigured ?? false
        let injectedContainer = containerHealth
        let injectedDocker = dockerHealth
        let injectedHost = hostHealth
        async let cltProbe: CLTState = {
            if let injectedCLT { return injectedCLT }
            // check() throws only CancellationError; a cancelled report is discarded by its caller.
            return (try? await CLTProbe().check()) ?? .missing
        }()
        async let tartProbe: TartHealth = {
            if let injectedTart { return injectedTart }
            return await TartHealthProbe(configuredPath: tartPath).check()
        }()
        let installProbe = self.installProbe
        async let install: DoctorReport.InstallSection? = {
            guard let installProbe else { return nil }
            return await installProbe()
        }()
        async let containerProbe: RuntimeHealth? = {
            guard wantsContainer else { return nil }
            if let injectedContainer { return injectedContainer }
            return await AppleContainerRuntime().health()
        }()
        async let dockerProbe: RuntimeHealth? = {
            guard wantsDocker else { return nil }
            if let injectedDocker { return injectedDocker }
            return await DockerRuntime(image: parsed?.docker?.image ?? "kinhin-ci-linux").health()
        }()
        async let hostProbe: RuntimeHealth? = {
            guard wantsHost else { return nil }
            if let injectedHost { return injectedHost }
            return await HostRuntime().health()
        }()
        let resolvedCLT = await cltProbe
        let resolvedTart = await tartProbe
        let resolvedContainerHealth = await containerProbe
        let resolvedDockerHealth = await dockerProbe
        let resolvedHostHealth = await hostProbe

        // Image listings (they need the health verdicts), concurrently.
        let containerWanted = parsed?.container?.image
        let dockerConfig = parsed?.docker
        let injectedContainerImages = containerImages
        let injectedDockerImages = dockerImages
        // The listings come from the shared image inventory — the same
        // "ask a runtime for its images" the checklist's rows and
        // `kinhin image list` use, so the doctor ships no copy of its own.
        async let containerImagesProbe: ImageInventory.RuntimeImages? = {
            if let injectedContainerImages { return injectedContainerImages }
            guard containerWanted != nil, resolvedContainerHealth?.isReady == true else { return nil }
            return await ImageInventory.listing(runtime: .container, config: parsed, sizes: true)
        }()
        async let dockerImagesProbe: ImageInventory.RuntimeImages? = {
            if let injectedDockerImages { return injectedDockerImages }
            guard dockerConfig != nil, resolvedDockerHealth?.isReady == true else { return nil }
            return await ImageInventory.listing(runtime: .docker, config: parsed, sizes: true)
        }()
        let resolvedContainerImages = await containerImagesProbe
        let resolvedDockerImages = await dockerImagesProbe
        var dockerArchitecture: String?
        if let cfg = parsed, let dockerConfig = cfg.docker, dockerImages == nil,
            resolvedDockerHealth?.isReady == true, let listed = resolvedDockerImages
        {
            let found = ImageInventory.section(.docker, config: cfg, images: listed)
                .entries.contains { $0.role == .base && $0.present }
            if found {
                dockerArchitecture = await DockerRuntime(image: dockerConfig.image).imageArchitecture(
                    of: dockerConfig.image)
            }
        }
        // With the health injected the checklist assumes the kernel is
        // installed; a live run reads it once here.
        let kernelInstalled: Bool? =
            (containerHealth == nil && resolvedContainerHealth?.isReady == true)
            ? AppleContainerRuntime.hasInstalledKernel() : nil

        // The checklist sees the same token source as the auth report — one
        // source of truth (live → real Keychain, tests → fixture). A read that
        // fails is recorded so the checklist shows the error, not "missing".
        var tokenFailures: [String: String] = [:]
        func stored(_ key: String, _ read: () throws -> String?) -> Bool {
            do {
                return try read() != nil
            } catch {
                tokenFailures[key] = error.localizedDescription
                return false
            }
        }
        let tokenReads = TokenReads()
        let accountLoad = self.accountLoad
        let sharedAccountLoad: @Sendable (ForgeID, String) throws -> String? = { forge, name in
            try tokenReads.read("\(forge.rawValue):\(name)") { try accountLoad(forge, name) }
        }
        var accountStored: [String: Bool] = [:]
        for account in parsed?.accounts ?? [] {
            accountStored[account.name] = stored("account:\(account.name)") {
                try sharedAccountLoad(account.forge, account.name)
            }
        }
        let detailed = await SetupStatusComputer(
            host: resolvedHost,
            clt: resolvedCLT,
            tartHealth: resolvedTart,
            tartList: tartList,
            config: config,
            accountTokensStored: accountStored,
            tokenReadFailures: tokenFailures,
            containerHealth: resolvedContainerHealth,
            containerImages: resolvedContainerImages?.names,
            containerKernelInstalled: kernelInstalled,
            dockerHealth: resolvedDockerHealth,
            dockerImages: resolvedDockerImages?.names,
            dockerImageArchitecture: dockerArchitecture,
            hostHealth: resolvedHostHealth
        ).computeDetailed()
        let status = detailed.status

        let authReport = AuthStatusReporter.report(config: parsed, load: authLoad, loadAccount: sharedAccountLoad)

        var resolvedRegistryCache = registryCache
        if resolvedRegistryCache == nil, containerHealth == nil, parsed?.container?.usesDockerCache == true {
            resolvedRegistryCache = await Self.registryCacheStatus(
                runtimeReady: resolvedContainerHealth?.isReady == true,
                cache: DockerRegistryCache(
                    ttlHours: parsed?.container?.effectiveRegistryCacheTTLHours
                        ?? DockerRegistryCache.defaultTTLHours))
        }
        var resolvedInstall = containerInstall
        if resolvedInstall == nil, containerHealth == nil, wantsContainer {
            resolvedInstall = await AppleContainerInstall.probe()
        }
        // A task can use either runtime without its config section; then only a real report probes it.
        let tasks = softnetInstalled == nil ? parsed?.tasks ?? [] : []
        var resolvedKernel = containerKernel
        if resolvedKernel == nil, containerHealth == nil,
            resolvedContainerHealth?.isReady ?? tasks.contains(where: { $0.runtime == .container })
        {
            resolvedKernel = await AppleContainerKernel.probe()
        }
        var resolvedVersions = dockerVersions
        if resolvedVersions == nil, dockerHealth == nil,
            resolvedDockerHealth?.isReady ?? tasks.contains(where: { $0.runtime == .docker })
        {
            resolvedVersions = await DockerVersions.probe()
        }
        let containerSection = Self.containerSection(
            config: parsed, health: resolvedContainerHealth, images: resolvedContainerImages, host: resolvedHost,
            registryCache: resolvedRegistryCache, install: resolvedInstall, kernel: resolvedKernel)
        let dockerSection = Self.dockerSection(
            config: parsed, health: resolvedDockerHealth, images: resolvedDockerImages,
            imageArchitecture: dockerArchitecture, versions: resolvedVersions)
        let dockerAvailability = dockerAvailabilitySection(host: resolvedHost)
        let hostSection = Self.hostSection(config: parsed, health: resolvedHostHealth)
        var resolvedSandboxChecks = sandboxChecks
        if resolvedSandboxChecks == nil, hostHealth == nil,
            wantsHost || parsed?.tasks.contains(where: \.runsSandboxed) == true
        {
            // Throws only CancellationError; a cancelled report is discarded by its caller.
            resolvedSandboxChecks = try? await SandboxRequirements().probe().checks
        }
        let sandboxSection = Self.sandboxSection(config: parsed, checks: resolvedSandboxChecks)
        var resolvedSandboxUser = sandboxUserStatus
        if resolvedSandboxUser == nil, hostHealth == nil, sandboxChecks == nil {
            // Throws only CancellationError, as above.
            resolvedSandboxUser = try? await SandboxUserStatus.probe(checkingSudo: checksSandboxSudo)
        }
        let sandboxUserSection = Self.sandboxUserSection(config: parsed, status: resolvedSandboxUser)
        // Shared toolchain cache — directory state only (no live mounts probed).
        let cacheSection = Self.toolchainCacheSection(config: parsed)

        // The local-VM half of the base-image verdict uses the same tart list
        // the checklist fetched.
        let tartImages =
            tartList.map { ImageInventory.RuntimeImages(tartEntries: $0) }
            ?? detailed.tartImages
        let tartBaseImageSection = Self.tartBaseImageSection(config: parsed, tartImages: tartImages)
        let images = imageSections(
            config: parsed, tartImages: tartImages, containerImages: resolvedContainerImages,
            dockerImages: resolvedDockerImages)
        let diskPressure = Self.diskPressureSection(config: parsed, host: resolvedHost)
        let capacitySection = Self.capacitySection(config: parsed, host: resolvedHost)

        #if canImport(Security)
            let tokenFileIsPlain = false
        #else
            let tokenFileIsPlain = self.tokenFileIsPlain ?? (TokenFile.forService("doctor").keySource == .none)
        #endif
        // Probed only for a real report: an injected `softnetInstalled` says nothing about the binary on this Mac.
        var softnetHasRules: Bool?
        var softnetRunsAsRoot: Bool?
        var tartHasRules: Bool?
        var containerHasVMInit: Bool?
        if softnetInstalled == nil {
            if let softnet = Paths.findExecutable(named: "softnet", override: nil) {
                softnetHasRules = await Self.softnetAcceptsRules(softnet, shell: Shell())
                softnetRunsAsRoot = Self.isSetUIDRoot(softnet)
            }
            // Only where Tart itself is probed: an injected health means no real `tart` runs.
            if tartHealth == nil, let tart = Paths.findExecutable(named: "tart", override: tartPath) {
                tartHasRules = await Self.tartAcceptsRules(tart, shell: Shell())
            }
            if wantsContainer, containerHealth == nil, resolvedContainerHealth?.isReady == true,
                let container = Paths.findExecutable(named: "container", override: nil)
            {
                containerHasVMInit = await Self.containerNamesVMInit(container, shell: Shell())
            }
        }
        let security = Self.securitySection(
            config: parsed, softnetInstalled: softnetInstalled, tartHealthy: Self.tartSection(from: resolvedTart).ok,
            hostKeyUnpinned: GuestHostKeyPinning.recordedFallback(
                marker: hostKeyMarker ?? GuestHostKeyPinning.markerURL),
            tokenFileIsPlain: tokenFileIsPlain,
            usesTart: parsed?.usesTart(host: resolvedHost) ?? true, softnetHasRules: softnetHasRules,
            oneJobUnenforced: Self.oneJobUnenforcedAccounts(
                config: parsed, directory: oneJobDirectory ?? OneJobEnforcement.directory),
            hostScopeRefused: HostScopeRecord.refusedAccounts(
                config: parsed, in: oneJobDirectory ?? OneJobEnforcement.directory),
            softnetRunsAsRoot: softnetRunsAsRoot, tartHasRules: tartHasRules, containerHasVMInit: containerHasVMInit,
            runtimeAdvisories: (resolvedVersions?.warnings ?? []) + [resolvedKernel?.warning].compactMap { $0 })

        // Network: only when asked (`--check-tokens`); nil means "not checked".
        let tokenChecks: [DoctorReport.TokenCheck]? =
            checkTokens ? await tokenChecks(accounts: parsed?.accounts ?? [], load: sharedAccountLoad) : nil

        let alertsSection = Self.alertsSection(config: parsed, tokenStored: alertsTokenStored)
        let storageSection = Self.storageSection(config: parsed, preflight: storagePreflight)

        var report = DoctorReport(
            host: resolvedHost,
            clt: Self.cltSection(from: resolvedCLT),
            tart: Self.tartSection(from: resolvedTart),
            container: containerSection,
            docker: dockerSection,
            dockerAvailability: dockerAvailability,
            hostRuntime: hostSection,
            toolchainCache: cacheSection,
            auth: authReport,
            checks: status.checks,
            ready: status.ready && authReport.allGood && (security?.ok ?? true) && (alertsSection?.ok ?? true)
                && (storageSection?.ok ?? true) && (tokenChecks?.allSatisfy(\.ok) ?? true)
                && (sandboxSection.map { !$0.required || $0.ok } ?? true)
                && (sandboxUserSection.map { !$0.required || $0.status.ok } ?? true),
            capacity: capacitySection,
            tartBaseImage: tartBaseImageSection,
            security: security,
            imageTotalGB: images.totalGB,
            imagePrune: images.prune,
            diskPressure: diskPressure,
            tokenChecks: tokenChecks, alerts: alertsSection, storage: storageSection,
            imageToolchains: images.toolchains
        )
        report.sandbox = sandboxSection
        report.sandboxUser = sandboxUserSection
        report.install = await install
        return report
    }
}
