import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Which isolation the fleet engine builds each instance with, and what it does with instances that have less.
final class IsolationEngineTests: XCTestCase {
    private func config(_ isolation: IsolationMode?, scope: String = "acme/widgets") -> KinhinConfig {
        var config = makeTestConfig(repo: scope)
        config.isolation = isolation
        return config
    }

    private func makeEngine(
        _ config: KinhinConfig, tart: FakeTart = FakeTart(), github: FakeGitHub = FakeGitHub(),
        store: FleetStore = makeTestStore(), macOS: Bool = true
    ) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20))
        dependencies.isMacOSGuest = { _ in macOS }
        return FleetEngine(
            config: config, github: github, tart: tart, store: store, ssh: FakeSSH(), host: testHost,
            dependencies: dependencies)
    }

    private func routes(_ entries: [(String, IsolationMode)]) -> KinhinConfig.RuntimeConfig {
        KinhinConfig.RuntimeConfig(routes: entries.map { .init(pattern: $0.0, runtime: .tart, isolation: $0.1) })
    }

    // MARK: - Requirement

    func testUnsetModeIsStrictBecauseTheJobsOriginIsUnknown() {
        XCTAssertEqual(FleetEngine.requiredMode(config: config(nil), account: "github"), .strict)
        XCTAssertEqual(FleetEngine.requiredMode(config: config(nil), account: nil), .strict)
        XCTAssertEqual(FleetEngine.requiredMode(config: config(.shared), account: "github"), .shared)
        XCTAssertEqual(FleetEngine.requiredMode(config: config(.off), account: nil), .off)
    }

    func testAWorkflowRouteTightensARepositoryAccount() {
        var cfg = config(.shared)
        cfg.runtimes = routes([("acme/widgets@Release", .strict)])
        XCTAssertEqual(FleetEngine.requiredMode(config: cfg, account: "github"), .strict)
    }

    func testAnOverrideCanTightenButNeverLoosenAnOrgAccount() {
        var loose = config(nil, scope: "acme")
        loose.projects = [.init(pattern: "acme/widgets", isolation: .shared)]
        XCTAssertEqual(
            FleetEngine.requiredMode(config: loose, account: "github"), .strict,
            "the org's other repositories can hand the runner a job too")
        var tight = config(.shared, scope: "acme")
        tight.projects = [.init(pattern: "acme/widgets", isolation: .strict)]
        XCTAssertEqual(FleetEngine.requiredMode(config: tight, account: "github"), .strict)
    }

    /// `acme/platform` may be a subgroup holding many projects, so no override may loosen it.
    func testNoOverrideLoosensAGitLabScope() {
        var cfg = config(nil)
        cfg.accounts = [.init(name: "gitlab", forge: .gitlab, scope: "acme/platform")]
        cfg.projects = [.init(pattern: "acme/*", isolation: .shared)]
        XCTAssertEqual(FleetEngine.requiredMode(config: cfg, account: "gitlab"), .strict)
        cfg.projects = [.init(pattern: "acme/platform", isolation: .off)]
        XCTAssertEqual(FleetEngine.requiredMode(config: cfg, account: "gitlab"), .strict)
        cfg.isolation = .shared
        XCTAssertEqual(FleetEngine.requiredMode(config: cfg, account: "gitlab"), .shared)
        cfg.projects = [.init(pattern: "acme/*", isolation: .strict)]
        XCTAssertEqual(FleetEngine.requiredMode(config: cfg, account: "gitlab"), .strict)
    }

    // MARK: - Spawning

    func testAnUnsetFleetBuildsStrictInstances() async throws {
        var cfg = config(nil)
        cfg.runnersPerVM = 4
        cfg.runnerUserSudo = true
        cfg.vm.ephemeral = false
        let tart = FakeTart()
        let github = FakeGitHub()
        github.queueDepth = 1
        let engine = makeEngine(cfg, tart: tart, github: github)

        try await engine.reconcileOnce()
        try await waitUntil { await engine.status().records.first?.phase == .ready }

        let records = await engine.status().records
        let record = try XCTUnwrap(records.first)
        XCTAssertEqual(record.isolation, "strict")
        XCTAssertEqual(record.runners, 4, "runners_per_vm applies to a strict macOS VM")
        XCTAssertEqual(tart.runSoftnetRequired, [true])
        let route = engine.route(forRecord: record.id)
        XCTAssertEqual(route.isolation.origin, .unknown)
        XCTAssertEqual(route.cacheAccess, .off)
        XCTAssertFalse(route.runnerUserSudo)
        XCTAssertTrue(route.ephemeral, "a strict instance serves one job whatever vm.ephemeral says")
    }

    func testAnExplicitSharedFleetKeepsItsRunnersAndSudo() async throws {
        var cfg = config(.shared)
        cfg.runnersPerVM = 2
        cfg.runnerUserSudo = true
        let github = FakeGitHub()
        github.queueDepth = 1
        let engine = makeEngine(cfg, github: github)

        try await engine.reconcileOnce()
        try await waitUntil { await engine.status().records.first?.phase == .ready }

        let records = await engine.status().records
        let record = try XCTUnwrap(records.first)
        XCTAssertEqual(record.runners, 2)
        XCTAssertTrue(engine.route(forRecord: record.id).runnerUserSudo)
    }

    // MARK: - Reuse

    private func record(_ id: String, _ phase: VMPhase, isolation: String?) -> VMRecord {
        var record = VMRecord(id: id, phase: phase)
        record.runtimeID = .tart
        record.isolation = isolation
        record.pooled = phase == .warm ? true : nil
        return record
    }

    func testAWeakerWarmInstanceIsNeverClaimed() {
        let store = makeTestStore()
        store.upsert(record("kinhin-warm", .warm, isolation: "shared"))
        let engine = makeEngine(config(nil), store: store)

        engine.claimWarm(id: "kinhin-warm", account: "github")

        XCTAssertEqual(store.all.first?.phase, .warm)
        XCTAssertNil(store.all.first?.platform)
    }

    func testWeakerIdleInstancesAreRetiredAndABusyOneIsLeft() async {
        let store = makeTestStore()
        store.upsert(record("kinhin-warm", .warm, isolation: "shared"))
        store.upsert(record("kinhin-old", .ready, isolation: nil))
        store.upsert(record("kinhin-busy", .busy, isolation: "shared"))
        store.upsert(record("kinhin-fit", .ready, isolation: "strict"))
        let engine = makeEngine(config(nil), store: store)

        await engine.retireUnfitInstances()
        await engine.settleDeletes()

        XCTAssertEqual(Set(store.all.map(\.id)), ["kinhin-busy", "kinhin-fit"])
    }

    func testAnUnrecordedInstanceIsUnisolatedOnlyWhereTheConfigCanBuildOne() {
        XCTAssertEqual(FleetEngine.adoptedStamp(config: config(.off)), "none")
        XCTAssertNil(FleetEngine.adoptedStamp(config: config(.shared)))
        XCTAssertNil(FleetEngine.adoptedStamp(config: config(nil)))
    }

    /// Only a `strict` instance's runner is single-use: a `shared` one may be running its next job.
    func testOnlyAStrictInstancesRunnerIsSingleUse() {
        let store = makeTestStore()
        store.upsert(record("kinhin-strict", .ready, isolation: "strict"))
        store.upsert(record("kinhin-shared", .ready, isolation: "shared"))
        store.upsert(record("kinhin-old", .ready, isolation: nil))
        let engine = makeEngine(config(nil), store: store)

        XCTAssertTrue(engine.isStrictSingleRunner(["kinhin-strict"]))
        XCTAssertFalse(engine.isStrictSingleRunner(["kinhin-shared"]))
        XCTAssertFalse(engine.isStrictSingleRunner(["kinhin-old"]))
        XCTAssertFalse(engine.isStrictSingleRunner(["kinhin-strict-r1", "kinhin-strict-r2"]))
        XCTAssertFalse(engine.isStrictSingleRunner(["kinhin-unknown"]))
    }

    // MARK: - Reload

    func testEditingARouteModeNeedsARebuild() {
        var old = config(.shared)
        old.runtimes = routes([("acme/widgets", .shared)])
        var new = old
        new.runtimes = routes([("acme/widgets", .strict)])
        XCTAssertTrue(FleetEngine.restartRequired(from: old, to: new))
        XCTAssertFalse(FleetEngine.restartRequired(from: old, to: old))
    }

    func testARouteMovingToTheHostUnderStrictNeedsARebuild() {
        // No `isolation:` line changes, but the host route now inherits `strict`, so host jobs must be refused.
        var old = config(.strict)
        old.runtimes = KinhinConfig.RuntimeConfig(routes: [
            .init(pattern: "acme/tools", runtime: .host, isolation: .off),
            .init(pattern: "acme/widgets", runtime: .tart),
        ])
        var new = old
        new.runtimes?.routes[1].runtime = .host
        XCTAssertEqual(old.hostSandboxMode, .unisolated)
        XCTAssertNotEqual(new.hostSandboxMode, .unisolated)
        XCTAssertTrue(FleetEngine.restartRequired(from: old, to: new))
    }
}
