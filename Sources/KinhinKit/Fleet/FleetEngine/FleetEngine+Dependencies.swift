import Foundation

extension FleetEngine {
    /// The collaborators an engine is built with, fixed for its lifetime.
    /// The defaults are production's (Keychain tokens); tests inject
    /// hermetic ones.
    public struct Dependencies: Sendable {
        /// Builds each account's GitHub client; nil → the `github` client
        /// handed to the designated initializer serves every account.
        public var githubFactory: GitHubClientFactory?
        /// Resolves an account's token (forge, account name).
        public var tokenLoader: @Sendable (ForgeID, String) throws -> String?
        /// Host snapshot for the pre-spawn disk guard; nil → the
        /// construction-time `host` (hermetic).
        public var hostProbe: (@Sendable () -> HostResources)?
        /// How long a detach waits for cancelled lifecycle tasks.
        public var lifecycleDrainTimeout: Duration
        /// Pause between consecutive instance spawns in one reconcile pass,
        /// so disk I/O does not stampede. Not applied after the last spawn.
        public var spawnStagger: Duration
        /// Interval of the ephemeral runner exit watch (tests shorten it).
        public var exitWatchInterval: Duration
        /// Liveness and orphan-sweep timings (tests shorten them).
        public var watchdog: Watchdog
        /// How long the exit watchers share one runner list per account;
        /// nil → five exit-watch intervals (5 s in production).
        public var runnerCacheTTL: Duration?
        /// Index of derived per-project images; nil → the state directory's.
        var projectImageStore: ProjectImageStore?
        /// Replaces the real image bake (tests); nil → `ImagePreparer`.
        var projectBake: ProjectImageBuilder.Bake?
        /// Healing fixes outside the engine; `.inert` unless production wiring says otherwise.
        public var healingHost: HealingHostActions = .inert
        /// What a benchmark started through this engine runs host commands on (tests inject a fake).
        var benchmarkShell: ShellRunning = Shell()
        /// The host CPU and RAM the pressure signal reads; the live probe unless a test replaces it.
        public var hostUsageSampler: any HostUsageSampling = HostUsageProbe()
        /// Registry access for image updates; nil → the engine never checks (tests).
        var imageUpdates: ImageUpdateDependencies?
        /// Healing cadences (tests shorten them).
        var healingTimings = HealingAgent.Timings()
        /// The advisor for problems no rule covers; nil → none.
        public var healingAdvisor: (any HealingAdvisor)?
        /// Where instances are recorded and admitted beside tasks'; nil → no shared limit (tests).
        var instanceLedger: InstanceLedger?
        /// Where unenforced one-job registrations are recorded; nil → nowhere (tests).
        var oneJobDirectory: URL?
        /// Replaces `tart get` (tests).
        var isMacOSGuest: (@Sendable (String) async -> Bool)?
        /// The runners that stay outside their guest (tests fake them).
        var outsideRunners: any OutsideRunning = LiveOutsideRunners()
        /// Whether the Apple container CLI is at a path; the filesystem unless a test, on a host without it, says so.
        var containerCLIExists: @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
        /// The step pairings `strict` serves; nil → `StepPairings.served` (tests turn one on).
        var servedPairings: Set<StepPairing>?
        /// Whether this host is a Mac, where `strict` refuses Docker; nil → this host's own answer (tests name one).
        var isMacOSHost: Bool?
        /// Whether the docker CLI is at a path; the filesystem unless a test, on a host without it, says so.
        var dockerCLIExists: @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
        /// The telemetry handle; the no-op unless the host process started a `TelemetryService`.
        public var telemetry: Telemetry = .noop
        /// Where the Docker Hub cache keeps its data; nil → `DockerRegistryCache.defaultDataDirectory` (tests point it
        /// at a temporary directory).
        var registryCacheDirectory: URL?
        /// Claims the host's single-engine lock before the engine starts; throws when another process owns the
        /// fleet. nil → no claim (tests, which build many engines).
        public var claimHost: (@Sendable () throws -> Void)?
        /// Records that a fleet is running, for a daemon respawned after a crash; nil → nowhere (tests).
        var runStamp: FleetRunStamp?
        /// Writes down each decision the engine makes; nil → nothing is recorded.
        var decisions: DecisionRecorder?

        public init(
            githubFactory: GitHubClientFactory? = nil,
            tokenLoader: @escaping @Sendable (ForgeID, String) throws -> String? = {
                try KeychainTokenStore.load(forge: $0, name: $1)
            },
            hostProbe: (@Sendable () -> HostResources)? = nil,
            lifecycleDrainTimeout: Duration = .seconds(15),
            spawnStagger: Duration = .milliseconds(1500),
            exitWatchInterval: Duration = .seconds(1),
            watchdog: Watchdog = Watchdog(),
            runnerCacheTTL: Duration? = nil
        ) {
            self.githubFactory = githubFactory
            self.tokenLoader = tokenLoader
            self.hostProbe = hostProbe
            self.lifecycleDrainTimeout = lifecycleDrainTimeout
            self.spawnStagger = spawnStagger
            self.exitWatchInterval = exitWatchInterval
            self.watchdog = watchdog
            self.runnerCacheTTL = runnerCacheTTL
        }

        /// Production: the Keychain and a live disk probe (the GitHub
        /// client factory comes from the convenience initializer). The healing
        /// advisor is the one `healing` names.
        public static func live(healing: KinhinConfig.HealingConfig = .default) -> Dependencies {
            var live = Dependencies(hostProbe: { ResourceProbe().snapshot() })
            live.healingHost = .live
            live.imageUpdates = .live()
            live.claimHost = { try DaemonLock.holdForProcess() }
            live.runStamp = FleetRunStamp()
            live.instanceLedger = .shared
            live.oneJobDirectory = OneJobEnforcement.directory
            live.telemetry = TelemetryService.shared.telemetry
            live.healingAdvisor = HealingAdvisors.production(config: healing)
            live.healingTimings = HealingAdvisors.productionTimings()
            live.decisions = .from(environment: ProcessInfo.processInfo.environment)
            return live
        }
    }
}
