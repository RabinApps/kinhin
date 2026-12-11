import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `tart_softnet`, `runner_sandbox` and `runner_user_sudo` are fixed when an instance is built: an instance built
/// before a setting was tightened must not go on serving jobs.
final class IsolationStampTests: XCTestCase {
    private func config(_ edit: (inout KinhinConfig) -> Void = { _ in }) -> KinhinConfig {
        var config = makeTestConfig(repo: "acme/widgets")
        config.isolation = .shared
        edit(&config)
        return config
    }

    private func makeEngine(_ config: KinhinConfig, store: FleetStore, tart: FakeTart = FakeTart()) -> FleetEngine {
        FleetEngine(
            config: config, github: FakeGitHub(), tart: tart, store: store, ssh: FakeSSH(), host: testHost,
            dependencies: .init(tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20)))
    }

    /// A `shared` instance as a build without the stamps wrote it.
    private func record(_ id: String, _ phase: VMPhase, runners: Int = 1) -> VMRecord {
        var record = VMRecord(id: id, phase: phase)
        record.runtimeID = .tart
        record.isolation = "shared"
        record.runners = runners
        record.pooled = phase == .warm ? true : nil
        return record
    }

    private func survivors(of records: [VMRecord], under config: KinhinConfig) async -> Set<String> {
        let store = makeTestStore()
        for record in records { store.upsert(record) }
        let engine = makeEngine(config, store: store)
        await engine.retireUnfitInstances()
        await engine.settleDeletes()
        return Set(store.all.map(\.id))
    }

    private var idleAndBusy: [VMRecord] {
        [record("kinhin-warm", .warm), record("kinhin-ready", .ready), record("kinhin-busy", .busy)]
    }

    func testTurningOnSoftnetRetiresInstancesBootedWithoutIt() async {
        let left = await survivors(of: idleAndBusy, under: config { $0.tartSoftnet = true })
        XCTAssertEqual(left, ["kinhin-busy"])
    }

    func testTurningOnTheSandboxRetiresInstancesBuiltWithoutIt() async {
        let left = await survivors(of: idleAndBusy, under: config { $0.runnerSandbox = true })
        XCTAssertEqual(left, ["kinhin-busy"])
    }

    func testTurningOffRunnerSudoRetiresSharedGuestsBuiltWithIt() async {
        let records = [record("kinhin-many", .ready, runners: 2), record("kinhin-one", .ready)]
        let left = await survivors(of: records, under: config { $0.runnersPerVM = 2 })
        XCTAssertEqual(left, ["kinhin-one"], "a lone runner is the guest's own user, with sudo either way")
    }

    /// `tart_softnet` can be turned off while a stopped VM waits to be booted again.
    func testAStampedInstanceKeepsSoftnetWhenItBootsAgain() {
        var stamped = record("kinhin-soft", .booting)
        stamped.softnet = true
        XCTAssertTrue(FleetEngine.policy(of: stamped).requiresSoftnet)
        XCTAssertFalse(FleetEngine.policy(of: record("kinhin-plain", .booting)).requiresSoftnet)
    }

    func testARecordFromBeforeTheStampsStillDecodes() throws {
        let json = """
            {"id": "kinhin-old", "phase": "ready", "createdAt": 0, "updatedAt": 0, "isolation": "shared"}
            """
        let old = try JSONDecoder().decode(VMRecord.self, from: Data(json.utf8))
        XCTAssertNil(old.softnet)
        XCTAssertNil(old.sandbox)
        XCTAssertNil(old.runnerSudo)
    }

    func testNothingIsRetiredWithoutATighterSetting() async {
        let records = [record("kinhin-many", .ready, runners: 2), record("kinhin-warm", .warm)]
        let left = await survivors(of: records, under: config { $0.runnerUserSudo = true })
        XCTAssertEqual(left, ["kinhin-many", "kinhin-warm"])
    }

    func testAFreshInstanceSatisfiesTheSettingsItWasBuiltWith() async throws {
        let cfg = config {
            $0.tartSoftnet = true
            $0.runnerSandbox = true
            $0.runnersPerVM = 2
        }
        let store = makeTestStore()
        let github = FakeGitHub()
        github.queueDepth = 1
        let engine = FleetEngine(
            config: cfg, github: github, tart: FakeTart(), store: store, ssh: FakeSSH(), host: testHost,
            dependencies: .init(tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20)))

        try await engine.reconcileOnce()
        try await waitUntil { await engine.status().records.first?.phase == .ready }

        let built = try XCTUnwrap(store.all.first)
        XCTAssertTrue(engine.satisfiesIsolation(built, account: built.platform))
    }

    /// A warm instance is registered later than it is built, maybe after a setting was loosened.
    func testRegistrationRestampsWhatTheRunnersWereGiven() async throws {
        let store = makeTestStore()
        var warm = record("kinhin-warm", .warm)
        warm.sandbox = true
        store.upsert(warm)
        let engine = makeEngine(config(), store: store)

        engine.claimWarm(id: "kinhin-warm", account: "github")

        try await waitUntil { store.all.first?.sandbox == false }
        await engine.detachKeepingInstances()
    }

    func testEditingAnyOfThemNeedsARebuild() {
        for edit: (inout KinhinConfig) -> Void in [
            { $0.tartSoftnet = true }, { $0.runnerSandbox = true }, { $0.runnerUserSudo = true },
        ] {
            XCTAssertTrue(FleetEngine.restartRequired(from: config(), to: config(edit)))
        }
    }
}
