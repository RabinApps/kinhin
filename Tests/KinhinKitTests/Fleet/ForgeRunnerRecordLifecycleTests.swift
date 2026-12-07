import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Runner records on the forge that outlive or never match an instance: a runner listed (even offline) and then
/// gone finished its lifecycle, a listed runner that never comes online times out, and the sweep removes records of
/// ours that no instance record claims. Driven through `FakeGitLab` (per-runner records, `.deregisters`).
final class ForgeRunnerRecordLifecycleTests: XCTestCase {
    private func makeEngine(
        tart: FakeTart, grace: Duration = .seconds(600), runnersPerVM: Int = 1, runnerCacheTTL: Duration? = nil,
        idleGrace: Duration = .seconds(30), recorder: RecordingTelemetryBackend? = nil
    ) -> FleetEngine {
        var cfg = makeTestConfig()
        cfg.vmBootTimeout = 0
        cfg.runnersPerVM = runnersPerVM
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "t" }, exitWatchInterval: .milliseconds(20),
            watchdog: Watchdog(
                livenessInterval: .seconds(3600), orphanGrace: grace, registrationGrace: .milliseconds(300),
                idleGrace: idleGrace),
            runnerCacheTTL: runnerCacheTTL)
        if let recorder { dependencies.telemetry = Telemetry(backend: recorder) }
        return FleetEngine(
            config: cfg, github: FakeGitHub(), tart: tart, store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: dependencies)
    }

    private func addInstance(_ id: String, to engine: FleetEngine, tart: FakeTart) {
        var record = VMRecord(id: id, phase: .ready)
        record.runtimeID = .tart
        engine.store.upsert(record)
        tart.vms[id] = TartVM(name: id, source: "base", status: "running")
    }

    private func isGone(_ id: String, engine: FleetEngine) -> Bool {
        !engine.store.all.contains { $0.id == id }
    }

    /// A short job completes between two reads: the runner was listed (offline) but no poll saw it online. That is
    /// a finished runner, not a failed spawn.
    func testListedThenGoneRunnerIsNotCountedAsASpawnFailure() async throws {
        let tart = FakeTart()
        let engine = makeEngine(tart: tart)
        let forge = FakeGitLab()
        let vm = "kinhin-1717000000-a1b2c3d4"
        addInstance(vm, to: engine, tart: tart)
        forge.runnerList = [ForgeRunner(id: "1", name: vm, busy: false, online: false)]
        let task = Task { try await engine.awaitRunnerExit(id: vm, forge: forge) }
        defer { task.cancel() }

        try await Task.sleep(for: .milliseconds(120))
        forge.runnerList = []

        try await waitUntil(timeout: 10) { self.isGone(vm, engine: engine) }
        XCTAssertNil(engine.spawnBackoff.withLock { $0.entries[.tart] }, "a finished runner is not a failed spawn")
    }

    /// The forge made the record but the agent never connected: past the registration deadline the instance goes
    /// and the failure counts, instead of holding it to the six hour deadline.
    func testListedButNeverOnlineRunnerTimesOut() async throws {
        let tart = FakeTart()
        let engine = makeEngine(tart: tart)
        let forge = FakeGitLab()
        let vm = "kinhin-1717000000-a1b2c3d4"
        addInstance(vm, to: engine, tart: tart)
        forge.runnerList = [ForgeRunner(id: "1", name: vm, busy: false, online: false)]
        let task = Task { try await engine.awaitRunnerExit(id: vm, forge: forge) }
        defer { task.cancel() }

        try await waitUntil(timeout: 10) { self.isGone(vm, engine: engine) }
        XCTAssertEqual(engine.spawnBackoff.withLock { $0.entries[.tart]?.failures }, 1)
    }

    /// One slot never registers while two others are up and serving. That slot must not cost the slots that did
    /// register: the VM stays, and it is still recycled once its runners finish (not held to the six hour deadline).
    func testASlotThatNeverRegistersDoesNotTearDownTheVMForTheSlotsThatDid() async throws {
        let tart = FakeTart()
        let recorder = RecordingTelemetryBackend()
        // A runner-list cache that outlives the registration deadline makes the watcher read an empty list while the
        // forge still shows the runners that did register: the split that used to tear a multi-runner VM down.
        let engine = makeEngine(
            tart: tart, runnersPerVM: 3, runnerCacheTTL: .seconds(2), recorder: recorder)
        let forge = FakeGitLab()
        let vm = "kinhin-1717000000-a1b2c3d4"
        addInstance(vm, to: engine, tart: tart)
        forge.runnerList = []
        let task = Task { try await engine.awaitRunnerExit(id: vm, forge: forge) }
        defer { task.cancel() }

        try await Task.sleep(for: .milliseconds(60))
        forge.runnerList = [
            ForgeRunner(id: "1", name: "\(vm)-r1", busy: false, online: true),
            ForgeRunner(id: "2", name: "\(vm)-r2", busy: false, online: true),
        ]

        // Past the registration deadline: slot 3 never appeared, slots 1 and 2 are up.
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertFalse(isGone(vm, engine: engine), "a missing slot must not tear down the slots that registered")
        XCTAssertNil(engine.spawnBackoff.withLock { $0.entries[.tart] }, "a partial switch-on is not a failed spawn")
        // The half-registered VM is visible in telemetry, once, and only there.
        XCTAssertEqual(recorder.counterTotal(.errors), 1)
        let partial = try XCTUnwrap(recorder.counters.first { $0.name == Metric.Counter.errors.rawValue })
        XCTAssertEqual(partial.attributes[Metric.Attr.errorType], "runner_not_registered")
        XCTAssertEqual(partial.attributes[Metric.Attr.component], "lifecycle")

        // Its runners finish: the VM is recycled then, still without a spawn failure or a second count.
        forge.runnerList = []
        try await waitUntil(timeout: 10) { self.isGone(vm, engine: engine) }
        XCTAssertNil(engine.spawnBackoff.withLock { $0.entries[.tart] })
        XCTAssertEqual(recorder.counterTotal(.errors), 1, "counted once, not again at teardown")
    }

    /// A per-runner forge mints the record before the agent runs, so the failed slot is listed but never online.
    /// It is still a failed slot: the VM serves the slots that registered, and its lingering record neither tears
    /// the VM down nor blocks its recycle once the live runners finish.
    func testASlotListedButNeverOnlineDoesNotTearDownTheVMForTheSlotsThatDid() async throws {
        let tart = FakeTart()
        let recorder = RecordingTelemetryBackend()
        let engine = makeEngine(tart: tart, runnersPerVM: 3, recorder: recorder)
        let forge = FakeGitLab()
        let vm = "kinhin-1717000000-a1b2c3d4"
        addInstance(vm, to: engine, tart: tart)
        forge.runnerList = [
            ForgeRunner(id: "1", name: "\(vm)-r1", busy: false, online: true),
            ForgeRunner(id: "2", name: "\(vm)-r2", busy: false, online: true),
            ForgeRunner(id: "3", name: "\(vm)-r3", busy: false, online: false),
        ]
        let task = Task { try await engine.awaitRunnerExit(id: vm, forge: forge) }
        defer { task.cancel() }

        // Past the registration deadline: slot 3 has a record but never connected.
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertFalse(isGone(vm, engine: engine), "an offline record must not tear down the slots that registered")
        XCTAssertNil(engine.spawnBackoff.withLock { $0.entries[.tart] }, "a partial switch-on is not a failed spawn")
        XCTAssertEqual(recorder.counterTotal(.errors), 1)

        // Only the failed slot's record is left: the VM is recycled, not held open by it.
        forge.runnerList = [ForgeRunner(id: "3", name: "\(vm)-r3", busy: false, online: false)]
        try await waitUntil(timeout: 10) { self.isGone(vm, engine: engine) }
        XCTAssertEqual(recorder.counterTotal(.errors), 1, "counted once, not again at teardown")
    }

    /// A dropped slot is taken back when it comes online late: its job runs on the VM the other slots kept, and
    /// the VM is not recycled out from under it.
    func testALateRegistrationIsTakenBackAndItsJobIsNotLost() async throws {
        let tart = FakeTart()
        let recorder = RecordingTelemetryBackend()
        let engine = makeEngine(tart: tart, runnersPerVM: 3, recorder: recorder)
        let forge = FakeGitLab()
        let vm = "kinhin-1717000000-a1b2c3d4"
        addInstance(vm, to: engine, tart: tart)
        func runner(_ slot: Int, busy: Bool = false) -> ForgeRunner {
            ForgeRunner(id: "\(slot)", name: "\(vm)-r\(slot)", busy: busy, online: true)
        }
        forge.runnerList = [runner(1), runner(2)]
        let task = Task { try await engine.awaitRunnerExit(id: vm, forge: forge) }
        defer { task.cancel() }

        // Past the registration deadline: slot 3 is dropped and counted, the VM keeps the other two.
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertFalse(isGone(vm, engine: engine))
        XCTAssertEqual(recorder.counterTotal(.errors), 1)

        // Slot 3 registers late and takes a job while the first two finish around it.
        forge.runnerList = [runner(3, busy: true)]
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .busy }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(isGone(vm, engine: engine), "the late runner's VM was recycled under its job")

        forge.runnerList = []
        try await waitUntil(timeout: 10) { self.isGone(vm, engine: engine) }
        XCTAssertNil(engine.spawnBackoff.withLock { $0.entries[.tart] })
        XCTAssertEqual(recorder.counterTotal(.errors), 1, "taking a slot back is not a second failure")
    }

    /// An idle-grace forge never deregisters its runners, so a failed slot leaves no trace but its absence: the VM
    /// keeps the slots that registered and is still reclaimed by idleness, not by the six hour watch deadline.
    func testAnIdleGraceForgeWithOneFailedSlotKeepsTheVMAndRecyclesItByIdleness() async throws {
        let tart = FakeTart()
        let recorder = RecordingTelemetryBackend()
        let engine = makeEngine(
            tart: tart, runnersPerVM: 3, idleGrace: .milliseconds(800), recorder: recorder)
        let forge = FakeGitea()
        let vm = "kinhin-1717000000-a1b2c3d4"
        addInstance(vm, to: engine, tart: tart)
        forge.runnerList = [
            ForgeRunner(id: "1", name: "\(vm)-r1", busy: false, online: true),
            ForgeRunner(id: "2", name: "\(vm)-r2", busy: false, online: true),
        ]
        let task = Task { try await engine.awaitRunnerExit(id: vm, forge: forge) }
        defer { task.cancel() }

        // Past the registration deadline, inside the idle grace: kept for the slots that did register.
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertFalse(isGone(vm, engine: engine), "the failed slot must not cost the two that registered")
        XCTAssertEqual(recorder.counterTotal(.errors), 1)
        XCTAssertNil(engine.spawnBackoff.withLock { $0.entries[.tart] })

        try await waitUntil(timeout: 10) { self.isGone(vm, engine: engine) }
        XCTAssertTrue(tart.deleteCalls.contains(vm))
        XCTAssertEqual(recorder.counterTotal(.errors), 1)
    }

    // MARK: - Forge-side orphan sweep

    func testOfflineRecordOfOursWithNoInstanceIsRemovedAfterTheGrace() async throws {
        let engine = makeEngine(tart: FakeTart(), grace: .seconds(600))
        let forge = FakeGitLab()
        engine.forgeState.withLock { $0.byPlatform["gitlab"] = forge }
        forge.runnerList = [
            ForgeRunner(id: "1", name: "kinhin-1717000000-a1b2c3d4", busy: false, online: false),
            ForgeRunner(id: "2", name: "someone-elses-runner", busy: false, online: false),
        ]
        let start = Date()

        await engine.sweepOrphanRunnerRecords(now: start)
        XCTAssertTrue(forge.deletedRunnerIDs.isEmpty, "inside the grace period nothing is removed")

        await engine.sweepOrphanRunnerRecords(now: start.addingTimeInterval(601))
        XCTAssertEqual(forge.deletedRunnerIDs, ["1"], "only the generated name, never a foreign runner")
    }

    func testOnlineRecordOrOneWithAnInstanceIsNeverSwept() async throws {
        let engine = makeEngine(tart: FakeTart(), grace: .zero)
        let forge = FakeGitLab()
        engine.forgeState.withLock { $0.byPlatform["gitlab"] = forge }
        forge.runnerList = [
            ForgeRunner(id: "1", name: "kinhin-1717000000-a1b2c3d4", busy: false, online: true),
            ForgeRunner(id: "2", name: "kinhin-1717000001-a1b2c3d4-r2", busy: false, online: false),
        ]
        engine.store.upsert(VMRecord(id: "kinhin-1717000001-a1b2c3d4", phase: .ready))

        await engine.sweepOrphanRunnerRecords(now: Date().addingTimeInterval(10_000))

        XCTAssertTrue(forge.deletedRunnerIDs.isEmpty)
    }

    func testRunnerNameMapsToItsInstance() {
        XCTAssertEqual(FleetEngine.instanceName(ofRunner: "kinhin-1-ab-r3"), "kinhin-1-ab")
        XCTAssertEqual(FleetEngine.instanceName(ofRunner: "kinhin-1-ab"), "kinhin-1-ab")
    }
}
