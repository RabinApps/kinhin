import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Routing: label pools, job→pool assignment (workflow route →
/// repo route → label opt-in → default), the weighted capacity partition,
/// config parsing/validation, and the engine spawning per-runtime instances
/// from bucketed demand.
final class RuntimeRoutingTests: XCTestCase {
    // MARK: - Fixtures

    /// The fleet's architecture label is the host's own, as a runner self-labels (arm64 on Apple Silicon, x64 here).
    private let fleetLabels = ["self-hosted", "macos", LinuxPlatform.native.runnerLabel]

    private func mixedRoutes() -> [KinhinConfig.RuntimeConfig.Route] {
        [
            KinhinConfig.RuntimeConfig.Route(pattern: "acme/ios-app", runtime: .tart),
            KinhinConfig.RuntimeConfig.Route(pattern: "acme/api", runtime: .appleContainer),
            KinhinConfig.RuntimeConfig.Route(pattern: "acme/web@Linux-only checks", runtime: .appleContainer),
        ]
    }

    private func mixedConfig(
        defaultRuntime: RuntimeID = .tart, budget: [String: Double] = ["tart": 0.6, "appleContainer": 0.4]
    ) -> KinhinConfig.RuntimeConfig {
        KinhinConfig.RuntimeConfig(defaultRuntime: defaultRuntime, budget: budget, routes: mixedRoutes())
    }

    private func dockerConfig() -> KinhinConfig {
        var cfg = makeTestConfig()
        cfg.accounts = [AccountConfig(name: "github", forge: .github, scope: "acme")]
        cfg.docker = .init(image: "ghcr.io/acme/kinhin-ci-linux", cpus: 2, memoryGB: 4, maxSlots: 8)
        cfg.runtimes = KinhinConfig.RuntimeConfig(
            defaultRuntime: .tart,
            budget: ["tart": 0.5, "docker": 0.5],
            routes: [KinhinConfig.RuntimeConfig.Route(pattern: "acme/api", runtime: .docker)]
        )
        return cfg
    }

    private func jobs(_ defs: [(repo: String?, name: String, labels: [String]?)]) -> [ForgeJob] {
        defs.map { ForgeJob(name: $0.name, runnerName: nil, repository: $0.repo, labels: $0.labels) }
    }

    // MARK: - Pool construction

    func testSinglePoolWhenNoRoutingConfig() {
        let model = RuntimeConfigModel(config: nil, fleetLabels: fleetLabels, containerConfigured: false)
        XCTAssertEqual(model.pools.count, 1)
        XCTAssertEqual(model.defaultRuntime, .tart)
        XCTAssertNil(model.pools[.appleContainer])
    }

    func testSingleContainerPoolWhenContainerConfiguredWithoutRouting() {
        let model = RuntimeConfigModel(config: nil, fleetLabels: fleetLabels, containerConfigured: true)
        XCTAssertEqual(
            model.pools.count, 1, "no runtimes: section → the fleet stays single-pool (pre-routing behavior)")
        XCTAssertEqual(model.defaultRuntime, .appleContainer)
        XCTAssertTrue(model.pools[.appleContainer]?.labels.contains("kinhin-container") ?? false)
    }

    // MARK: - Linux guest pools never carry the fleet's macos label

    func testLinuxGuestPoolsDropTheFleetMacosLabel() {
        for runtime in [RuntimeID.appleContainer, .docker] {
            let labels = RuntimePool.labelsFor(runtime, fleetLabels: fleetLabels)
            XCTAssertFalse(
                labels.contains { $0.lowercased() == "macos" },
                "\(runtime) guests run Linux — a macos job would not run there")
            XCTAssertTrue(
                labels.contains { $0.lowercased() == LinuxPlatform.native.runnerLabel },
                "the architecture label stays")
        }
        XCTAssertTrue(
            RuntimePool.labelsFor(.tart, fleetLabels: fleetLabels).contains { $0.lowercased() == "macos" },
            "tart guests are macOS")
        XCTAssertTrue(
            RuntimePool.labelsFor(.host, fleetLabels: fleetLabels).contains { $0.lowercased() == "macos" },
            "host jobs run on macOS")
    }

    func testFleetLabelsReplaceDropsTheInheritedFleetLabels() {
        XCTAssertEqual(
            RuntimePool.labelsFor(
                .appleContainer, fleetLabels: fleetLabels, containerExtra: ["ce"],
                containerPlatform: .arm64, inheritingFleetLabels: false),
            ["ce", "kinhin-container"], "replace-not-add: the pool's own labels plus the marker")
        XCTAssertEqual(
            RuntimePool.labelsFor(
                .docker, fleetLabels: fleetLabels, dockerPlatform: .arm64, inheritingFleetLabels: false),
            ["arm64", "kinhin-docker"],
            "replace-not-add keeps the platform's architecture label alongside the marker")
        // Replace-not-add keeps the platform label as the pool's base label
        // (like the arm64 case above); x64 arrives with the base, before the
        // marker — not via the inherit-mode swap, which appends it last.
        XCTAssertEqual(
            RuntimePool.labelsFor(
                .docker, fleetLabels: fleetLabels, dockerPlatform: .amd64, inheritingFleetLabels: false),
            ["x64", "kinhin-docker"])
    }

    func testPoolLabelsForReflectsTheFleetLabelsOverride() {
        func config(containerFleetLabels: Bool? = nil, dockerFleetLabels: Bool? = nil) -> KinhinConfig {
            var cfg = makeTestConfig()
            // The apple-container pool must be configured to exist; a nil
            // fleetLabels is exactly the default (inherit) case under test.
            // Pinned to arm64 so the literal expectations hold on any host.
            cfg.container = .init(image: "kinhin-ci-linux", fleetLabels: containerFleetLabels, platform: .arm64)
            if let dockerFleetLabels {
                cfg.docker = .init(image: "kinhin-ci-linux", platform: .arm64, fleetLabels: dockerFleetLabels)
            }
            cfg.runtimes = KinhinConfig.RuntimeConfig(
                defaultRuntime: .tart, budget: ["tart": 0.6, "appleContainer": 0.4], routes: [])
            return cfg
        }
        let replaced = RuntimeConfigModel.poolLabels(for: .appleContainer, config: config(containerFleetLabels: false))
        XCTAssertEqual(replaced, ["kinhin-container"])
        let inherited = RuntimeConfigModel.poolLabels(for: .appleContainer, config: config())
        XCTAssertNotNil(inherited)
        XCTAssertFalse(
            inherited!.contains { $0.lowercased() == "macos" },
            "the apple-container pool strips macos even when it inherits")
        XCTAssertTrue(inherited!.contains("kinhin-container"))
        let dockerReplaced = RuntimeConfigModel.poolLabels(for: .docker, config: config(dockerFleetLabels: false))
        XCTAssertEqual(dockerReplaced, ["arm64", "kinhin-docker"])
    }

    func testRouterSnapshotCarriesTheLabeledDefaultImage() {
        var cfg = makeTestConfig()
        cfg.imageLabels = ["linux-arm"]
        let snapshot = Router.Snapshot.make(config: cfg, host: testHost)
        XCTAssertTrue(
            snapshot.images.contains { $0.name == cfg.image && $0.labels == ["linux-arm"] },
            "the synthesized default entry advertises image_labels")
        XCTAssertTrue(
            snapshot.servedLabels.contains("linux-arm"),
            "forges need the default image's labels in the served set")

        var plainCfg = makeTestConfig()
        plainCfg.baseImage = "ghcr.io/cirruslabs/ubuntu:latest"  // Linux default, no labels
        let plain = Router.Snapshot.make(config: plainCfg, host: testHost)
        XCTAssertTrue(plain.images.contains { $0.name == plainCfg.image }, "the Linux default gets its entry too")

        let macOSCfg = makeTestConfig()
        XCTAssertEqual(
            Router.Snapshot.make(config: macOSCfg, host: testHost).images, macOSCfg.images,
            "a plain macOS default stays out of the image table")
    }

    func testMixedPoolsWhenRoutingConfigPresent() {
        let model = RuntimeConfigModel(config: mixedConfig(), fleetLabels: fleetLabels, containerConfigured: true)
        XCTAssertEqual(Set(model.pools.keys), [.tart, .appleContainer])
        XCTAssertEqual(model.pools[.tart]?.labels, fleetLabels, "tart pool keeps the fleet labels (macOS default pool)")
        XCTAssertTrue(model.pools[.appleContainer]?.labels.contains("kinhin-container") ?? false)
        XCTAssertTrue(model.pools[.appleContainer]?.labels.contains("self-hosted") ?? false)
    }

    // MARK: - Job → pool assignment

    private func router() -> (RuntimeConfigModel, RuntimePool, [RuntimeID: RuntimePool]) {
        let model = RuntimeConfigModel(config: mixedConfig(), fleetLabels: fleetLabels, containerConfigured: true)
        let defaultPool = model.pools[.tart]!
        return (model, defaultPool, model.pools)
    }

    func testRepoRoutePicksConfiguredRuntime() {
        let (model, defaultPool, pools) = router()
        let job = ForgeJob(name: "build", runnerName: nil, repository: "acme/ios-app", labels: nil)
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .tart)
        XCTAssertEqual(decision.via, "repo:acme/ios-app")
    }

    func testContainerRepoRoutePicksContainerPool() {
        let (model, defaultPool, pools) = router()
        let job = ForgeJob(name: "build", runnerName: nil, repository: "acme/api", labels: nil)
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .appleContainer)
        XCTAssertEqual(decision.via, "repo:acme/api")
    }

    /// Forges treat repository names case-insensitively and report them as their owner spells them.
    func testRoutesMatchARepositoryWhateverItsCase() {
        let (model, defaultPool, pools) = router()
        func via(_ repository: String, _ name: String) -> String {
            let job = ForgeJob(name: name, runnerName: nil, repository: repository, labels: nil)
            return RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools).via
        }
        XCTAssertEqual(via("Acme/API", "build"), "repo:acme/api")
        XCTAssertTrue(via("Acme/Web", "Linux-only checks / lint").hasPrefix("workflow:"))
        XCTAssertEqual(via("acme/api-2", "build"), "default")
    }

    func testWorkflowRouteOverridesRepoRoute() {
        let (model, defaultPool, pools) = router()
        // acme/web has no repo route, but its "Linux-only checks" workflow does.
        let job = ForgeJob(name: "Linux-only checks / lint", runnerName: nil, repository: "acme/web", labels: nil)
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .appleContainer)
        XCTAssertTrue(decision.via.hasPrefix("workflow:"), decision.via)
        // The same repo's other jobs fall to the default.
        let other = ForgeJob(name: "web tests / unit", runnerName: nil, repository: "acme/web", labels: nil)
        let fallback = RuntimeRouter.assign(job: other, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(fallback.pool.runtime, .tart)
        XCTAssertEqual(fallback.via, "default")
    }

    func testLabelOptInRoutesToContainerPool() {
        let (model, defaultPool, pools) = router()
        // No repo route for acme/web; the workflow opts in via runs-on.
        let job = ForgeJob(name: "lint", runnerName: nil, repository: "acme/web", labels: ["kinhin-container"])
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .appleContainer)
        XCTAssertEqual(decision.via, "label:kinhin-container")
    }

    // MARK: - Docker pool

    private func dockerRouter() -> (RuntimeConfigModel, RuntimePool, [RuntimeID: RuntimePool]) {
        let model = RuntimeConfigModel(
            config: dockerConfig().runtimes,
            fleetLabels: fleetLabels,
            containerConfigured: false,
            dockerConfigured: true
        )
        let defaultPool = model.pools[.tart]!
        return (model, defaultPool, model.pools)
    }

    func testDockerPoolJoinsRoutingWhenConfigured() {
        let (model, _, pools) = dockerRouter()
        XCTAssertEqual(Set(model.pools.keys), [.tart, .docker])
        XCTAssertTrue(model.pools[.docker]?.labels.contains("kinhin-docker") ?? false)
        XCTAssertTrue(model.pools[.docker]?.labels.contains("self-hosted") ?? false)
        _ = pools
    }

    func testDockerRepoRoutePicksDockerPool() {
        let (model, defaultPool, pools) = dockerRouter()
        let job = ForgeJob(name: "build", runnerName: nil, repository: "acme/api", labels: nil)
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .docker)
        XCTAssertEqual(decision.via, "repo:acme/api")
    }

    func testDockerLabelOptInRoutesToDockerPool() {
        let (model, defaultPool, pools) = dockerRouter()
        let job = ForgeJob(name: "lint", runnerName: nil, repository: "acme/other", labels: ["kinhin-docker"])
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .docker)
        XCTAssertEqual(decision.via, "label:kinhin-docker")
    }

    func testDockerPartitionRespectsMaxSlots() {
        // Weighted partition gives docker its share; the docker.max_slots
        // cap then clamps it (engine-side min()).
        let partition = RuntimeCapacity.partition(
            hostUsableCPU: 10, hostUsableMemoryGB: 28,
            weights: ["tart": 0.5, "docker": 0.5],
            defaultRuntime: .tart,
            shape: { $0 == .docker ? (2, 4) : (4, 8) }
        )
        XCTAssertEqual(partition.caps[.docker], 2, "5 CPU/14 GB → 2×(2 CPU, 4 GB)")
        XCTAssertEqual(partition.caps[.tart], 1)
    }

    func testSingleDockerPoolWhenOnlyDockerConfigured() {
        // Docker without any runtimes: section and without tart images →
        // the fleet's primary runtime becomes docker (engine precedence).
        let model = RuntimeConfigModel(
            config: nil,
            fleetLabels: fleetLabels,
            containerConfigured: false,
            dockerConfigured: true
        )
        XCTAssertEqual(model.defaultRuntime, .docker)
        XCTAssertEqual(model.pools.count, 1)
        XCTAssertTrue(model.pools[.docker]?.labels.contains("kinhin-docker") ?? false)
    }

    func testUnroutedJobFallsToDefaultPool() {
        let (model, defaultPool, pools) = router()
        let job = ForgeJob(name: "misc", runnerName: nil, repository: "acme/other", labels: nil)
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .tart)
        XCTAssertEqual(decision.via, "default")
    }

    func testWorkflowNameMatchingIsCaseInsensitive() {
        let (model, defaultPool, pools) = router()
        let job = ForgeJob(name: "linux-only checks / lint", runnerName: nil, repository: "acme/web", labels: nil)
        let decision = RuntimeRouter.assign(job: job, config: model, defaultPool: defaultPool, pools: pools)
        XCTAssertEqual(decision.pool.runtime, .appleContainer)
    }

    func testDemandBucketing() {
        let (model, _, _) = router()
        let bucketed = model.demandByPool(
            for: jobs([
                ("acme/ios-app", "build", nil),
                ("acme/api", "build", nil),
                ("acme/api", "build2", nil),
                ("acme/other", "misc", nil),
            ]), forgeID: .github)
        XCTAssertEqual(bucketed[.tart], 2, "ios-app route + default")
        XCTAssertEqual(bucketed[.appleContainer], 2, "api route counts 2")
    }

    // MARK: - Weighted capacity partition

    func testPartitionSplitsBudgetByWeights() {
        let partition = RuntimeCapacity.partition(
            hostUsableCPU: 10, hostUsableMemoryGB: 28,
            weights: ["tart": 0.6, "appleContainer": 0.4],
            defaultRuntime: .tart,
            shape: { $0 == .appleContainer ? (2, 4) : (4, 8) }
        )
        // tart: 6 CPU / 16.8 GB → 1 VM of (4, 8); remainder after containers.
        // appleContainer: 4 CPU / 11.2 GB → 2 containers of (2, 4).
        XCTAssertEqual(partition.caps[.appleContainer], 2)
        XCTAssertEqual(partition.caps[.tart], 1, "tart gets the 0.6 remainder: 6 CPU - 0 = 6 usable → 1 VM of 4")
    }

    func testPartitionRemainderGoesToDefault() {
        let partition = RuntimeCapacity.partition(
            hostUsableCPU: 8, hostUsableMemoryGB: 32,
            weights: ["appleContainer": 0.5],
            defaultRuntime: .tart,
            shape: { $0 == .appleContainer ? (2, 4) : (4, 8) }
        )
        XCTAssertEqual(partition.caps[.appleContainer], 2, "4 CPU/16 GB → 2×(2 CPU, 4 GB)")
        XCTAssertEqual(partition.caps[.tart], 1, "remainder 4 CPU/16 GB → 1×(4 CPU, 8 GB)")
    }

    func testPartitionWithoutWeightsGivesAllToDefault() {
        let partition = RuntimeCapacity.partition(
            hostUsableCPU: 8, hostUsableMemoryGB: 32,
            weights: [:],
            defaultRuntime: .tart,
            shape: { $0 == .appleContainer ? (2, 4) : (4, 8) }
        )
        XCTAssertEqual(partition.caps[.tart], 2)
        XCTAssertNil(partition.caps[.appleContainer], "unweighted non-default runtimes get no reserved partition")
    }

    // MARK: - Config parsing & validation

    func testRuntimesSectionParses() throws {
        let cfg = try ConfigLoader.parse(
            """
            accounts:
              - name: github
                forge: github
                scope: "acme"
            labels: ["kinhin"]
            container:
              image: "kinhin-ci-linux"
            runtimes:
              default: tart
              budget: {tart: 0.6, appleContainer: 0.4}
              routes:
                - pattern: "acme/api"
                  runtime: appleContainer
                - pattern: "acme/web@Nightly"
                  runtime: appleContainer
            """, host: .macOS())
        let runtimes = try XCTUnwrap(cfg.runtimes)
        XCTAssertEqual(runtimes.defaultRuntime, .tart)
        XCTAssertEqual(runtimes.routes.count, 2)
        XCTAssertEqual(runtimes.routes.first?.pattern, "acme/api")
        XCTAssertEqual(runtimes.budget["appleContainer"], 0.4)
    }

    func testRuntimesRejectsUnknownRuntime() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme"
                labels: ["kinhin"]
                runtimes:
                  routes:
                    - pattern: "acme/api"
                      runtime: kubernetes
                """, host: .macOS())
        ) { error in
            XCTAssertTrue("\(error)".contains("unknown runtime"), "got: \(error)")
        }
    }

    func testRuntimesRejectsDockerRoutesWithoutDockerConfig() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme"
                labels: ["kinhin"]
                runtimes:
                  routes:
                    - pattern: "acme/api"
                      runtime: docker
                """, host: .macOS())
        ) { error in
            XCTAssertTrue("\(error)".contains("no docker: section"), "got: \(error)")
        }
    }

    func testRuntimesRejectsContainerRoutesWithoutContainerConfig() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme"
                labels: ["kinhin"]
                runtimes:
                  routes:
                    - pattern: "acme/api"
                      runtime: appleContainer
                """, host: .macOS())
        ) { error in
            XCTAssertTrue("\(error)".contains("no container: section"))
        }
    }

    func testRuntimesRejectsOversubscribedBudget() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme"
                labels: ["kinhin"]
                container:
                  image: "img"
                runtimes:
                  budget: {tart: 0.8, appleContainer: 0.8}
                """, host: .macOS())
        ) { error in
            XCTAssertTrue("\(error)".contains("must be <= 1.0"))
        }
    }

    func testRuntimesRejectsMalformedPatterns() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme"
                labels: ["kinhin"]
                container:
                  image: "img"
                runtimes:
                  routes:
                    - pattern: "just-a-name"
                      runtime: tart
                """, host: .macOS())
        ) { error in
            XCTAssertTrue("\(error)".contains("owner/name"))
        }
    }

    func testRuntimesRejectsDuplicatePatterns() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: github
                    forge: github
                    scope: "acme"
                labels: ["kinhin"]
                container:
                  image: "img"
                runtimes:
                  routes:
                    - pattern: "acme/api"
                      runtime: appleContainer
                    - pattern: "acme/api"
                      runtime: tart
                """, host: .macOS())
        ) { error in
            XCTAssertTrue("\(error)".contains("duplicate"))
        }
    }

    // MARK: - Engine spawn selection (mixed fleet)

    private func makeEngine(runtimes: KinhinConfig.RuntimeConfig?) -> FleetEngine {
        var cfg = makeTestConfig()
        // Org scope: queued jobs carry repo attribution.
        cfg.accounts = [AccountConfig(name: "github", forge: .github, scope: "acme")]
        cfg.container = .init(image: "kinhin-ci-linux", cpus: 2, memoryGB: 4)
        cfg.runtimes = runtimes
        return FleetEngine(
            config: cfg, github: FakeGitHub(), tart: FakeTart(),
            store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            containerShell: ContainerFakingShell()
        )
    }

    func testEngineRoutesDemandToBothRuntimes() async throws {
        let engine = makeEngine(runtimes: mixedConfig())
        // The engine's forge demand comes from queuedJobs; bucketing is
        // covered by the router tests above. Here we pin selectRuntime
        // directly (deterministic, no sleeping spawn loop).
        let demand: [RuntimeID: Int] = [.tart: 1, .appleContainer: 2]
        let chosen = ScalePlan.selectRuntime(
            unmet: demand, active: [:], caps: [.tart: 1, .appleContainer: 2],
            fallback: engine.routing.defaultRuntime, poolExists: engine.routing.poolExists
        )
        XCTAssertEqual(chosen, .appleContainer, "most unmet demand wins")

        let afterCap = ScalePlan.selectRuntime(
            unmet: demand, active: [.appleContainer: 2], caps: [.tart: 1, .appleContainer: 2],
            fallback: engine.routing.defaultRuntime, poolExists: engine.routing.poolExists
        )
        XCTAssertEqual(afterCap, .tart, "exhausted partitions are skipped")
    }

    func testEngineStatusCarriesCapacityByRuntime() async throws {
        let engine = makeEngine(runtimes: mixedConfig())
        let status = await engine.status()
        let caps = try XCTUnwrap(status.capacityByRuntime)
        XCTAssertEqual(Set(caps.keys), Set(["tart", "appleContainer"]))
    }

    func testSinglePoolEngineHasNoPartitionStatus() async throws {
        let engine = makeEngine(runtimes: nil)
        let status = await engine.status()
        XCTAssertNil(status.capacityByRuntime, "single-pool fleets keep the legacy status shape")
    }

}
