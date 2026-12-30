import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The engine's side of healing: the signals it reads from records, alerts
/// and the spawn backoff, and the fixes it carries out.
final class FleetEngineHealingTests: XCTestCase {
    private func makeEngine(
        tart: FakeTart = FakeTart(), config: KinhinConfig = makeTestConfig(),
        host: HealingHostActions = .inert, store: FleetStore = makeTestStore(),
        github: FakeGitHub = FakeGitHub(), sampler: (any HostUsageSampling)? = nil
    ) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, watchdog: Watchdog(unwatchedGrace: .zero))
        dependencies.healingHost = host
        if let sampler { dependencies.hostUsageSampler = sampler }
        dependencies.healingTimings = HealingAgent.Timings(cooldown: 0, ageScale: 0, probeTTL: 0)
        return FleetEngine(
            config: config, github: github, tart: tart, store: store, ssh: FakeSSH(), host: testHost,
            dependencies: dependencies)
    }

    private func warmRecord(_ id: String) -> VMRecord {
        var record = VMRecord(id: id, phase: .warm, createdAt: Date().addingTimeInterval(-60))
        record.runtime = RuntimeID.tart.rawValue
        record.updatedAt = Date().addingTimeInterval(-60)
        return record
    }

    /// A registered, idle Tart instance of the base image, `age` seconds old, bound to `account` (nil: none).
    private func readyRecord(_ id: String, account: String? = nil, age: TimeInterval = 60) -> VMRecord {
        var record = VMRecord(id: id, phase: .ready, createdAt: Date().addingTimeInterval(-age))
        record.runtime = RuntimeID.tart.rawValue
        record.platform = account
        return record
    }

    private func markQueueEmpty(_ engine: FleetEngine) async {
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
    }

    // MARK: - Host pressure and the idle reclaim

    private struct FixedSampler: HostUsageSampling {
        let usage: HostUsage?
        func sample() -> HostUsage? { usage }
    }

    /// `min_runners` instances are the plan's floor: the reclaim keeps them (deleting them only had the next pass
    /// clone them again, every grace period), and removes the ready instance above the floor and the warm pool.
    func testTheReclaimKeepsTheMinRunnersFloor() async throws {
        var config = makeTestConfig()
        config.minRunners = 1
        config.healing.idleGrace = 60
        let engine = makeEngine(config: config)
        await markQueueEmpty(engine)
        let surplus = "kinhin-1700000000-aaaa0140"
        let floor = "kinhin-1700000000-aaaa0141"
        let warm = "kinhin-1700000000-aaaa0142"
        engine.store.upsert(readyRecord(surplus, age: 120))
        engine.store.upsert(readyRecord(floor, age: 60))
        engine.store.upsert(warmRecord(warm))

        let detail = try await engine.reclaimIdleInstances()
        XCTAssertTrue(detail.contains(surplus) && detail.contains(warm), detail)
        XCTAssertEqual(engine.store.all.map(\.id), [floor], "the min_runners floor is not reclaimed")

        // With only the floor left there is nothing to reclaim: no signal, so no delete-and-reclone loop.
        let start = Date(timeIntervalSince1970: 1_000_000)
        _ = await engine.fleetIdleSignal(now: start)
        let later = await engine.fleetIdleSignal(now: start.addingTimeInterval(60))
        XCTAssertNil(later)
    }

    /// A `min_idle` floor is kept the same way; a ready instance of an image with no floor is reclaimed.
    func testTheReclaimKeepsTheMinIdleFloor() async throws {
        var config = makeTestConfig()
        config.imageMinIdle = 1
        let engine = makeEngine(config: config)
        await markQueueEmpty(engine)
        let floor = "kinhin-1700000000-aaaa0143"
        let surplus = "kinhin-1700000000-aaaa0144"
        engine.store.upsert(readyRecord(floor))
        var other = readyRecord(surplus, age: 120)
        other.runtime = RuntimeID.docker.rawValue
        engine.store.upsert(other)

        let detail = try await engine.reclaimIdleInstances()
        XCTAssertTrue(detail.contains(surplus), detail)
        XCTAssertEqual(engine.store.all.map(\.id), [floor], "the min_idle floor is not reclaimed")
    }

    /// A busy fleet, or an idle one with nothing above its floors, raises no host-pressure signal: the reclaim
    /// could only defer, and a deferral journaled every cooldown pushed history out of the journal.
    func testHostPressureIsNotRaisedWhenTheReclaimHasNothingToDo() async {
        let hot = HostUsage(cpuPercent: 95, memoryUsedGB: 10, memoryTotalGB: 100)
        var config = makeTestConfig()
        config.minRunners = 1
        let engine = makeEngine(config: config, sampler: FixedSampler(usage: hot))
        await markQueueEmpty(engine)
        let id = "kinhin-1700000000-aaaa0145"
        var busy = readyRecord(id)
        busy.phase = .busy
        engine.store.upsert(busy)
        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0146"))
        let start = Date(timeIntervalSince1970: 1_000_000)
        await engine.healing.pass(actions: engine, now: start)
        await engine.healing.pass(actions: engine, now: start.addingTimeInterval(HostPressureWindow.defaultWindow))
        XCTAssertTrue(engine.hostUnderPressure)
        let busySignals = await engine.healingSignals(now: start.addingTimeInterval(HostPressureWindow.defaultWindow))
        XCTAssertFalse(busySignals.contains { $0.kind == .hostPressure }, "a busy fleet cannot reclaim")
        let journal = await engine.healingStatus().events
        XCTAssertFalse(journal.contains { $0.outcome == .expired }, "\(journal.map(\.detail))")

        // Idle, but only the min_runners floor is left: still nothing to reclaim.
        engine.store.remove(id: "kinhin-1700000000-aaaa0146")
        busy.phase = .ready
        engine.store.upsert(busy)
        let floorOnly = await engine.healingSignals(now: start.addingTimeInterval(HostPressureWindow.defaultWindow + 1))
        XCTAssertFalse(floorOnly.contains { $0.kind == .hostPressure }, "the floor is not reclaimable")
    }

    /// A long `poll_interval` does not make every queue read stale: the freshness allows three polls at the slower of
    /// `poll_interval` and the idle cadence.
    func testALongPollIntervalStillReadsTheQueueAsFresh() async {
        XCTAssertEqual(FleetEngine.queueFreshness(pollInterval: 5), TimeInterval(PollCadence.idleInterval * 3))
        XCTAssertEqual(FleetEngine.queueFreshness(pollInterval: 300), 900)
        var config = makeTestConfig()
        config.pollInterval = 300
        let engine = makeEngine(config: config)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date().addingTimeInterval(-400)
        }
        let idle = await engine.fleetIsIdle()
        XCTAssertTrue(idle, "a read one poll old is fresh")
    }

    /// The reclaim records what triggered it as the delete reason.
    func testTheReclaimReasonNamesItsTrigger() {
        XCTAssertTrue(FleetEngine.idleReclaimReason("cpu").contains("CPU"))
        XCTAssertTrue(FleetEngine.idleReclaimReason("memory").contains("memory"))
        XCTAssertTrue(FleetEngine.idleReclaimReason(nil).contains("idle_grace"))
    }

    /// Once one of an instance's registrations is gone, a failure removing the next does not put it back as ready
    /// (it would count as ready with a runner missing): it is torn down like the rest.
    func testAPartlyClearedInstanceIsRemovedNotRestored() async throws {
        let github = FakeGitHub()
        var config = makeTestConfig()
        config.runnersPerVM = 2
        let engine = makeEngine(config: config, github: github)
        await markQueueEmpty(engine)
        let id = "kinhin-1700000000-aaaa0147"
        engine.store.upsert(readyRecord(id, account: "github"))
        github.register(name: "\(id)-r1")
        github.register(name: "\(id)-r2")
        github.failDeletesAfter = 1

        let detail = try await engine.reclaimIdleInstances()
        XCTAssertTrue(detail.contains(id), detail)
        XCTAssertNil(engine.store.all.first { $0.id == id }, "a partly cleared instance is not restored")
        XCTAssertEqual(github.deletedRunnerIDs.count, 1)
    }

    /// A warm instance is never registered, so the reclaim asks no forge about it.
    func testAWarmInstanceNeedsNoRegistrationClearance() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(github: github)
        let id = "kinhin-1700000000-aaaa0148"
        github.register(name: id, busy: true)
        try await engine.clearRegistrations(of: warmRecord(id))
        XCTAssertTrue(github.deletedRunnerIDs.isEmpty)
    }

    func testHostPressureIsRaisedOnlyAfterTheWindow() async {
        let hot = HostUsage(cpuPercent: 95, memoryUsedGB: 10, memoryTotalGB: 100)
        let engine = makeEngine(sampler: FixedSampler(usage: hot))
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0100"))
        let start = Date(timeIntervalSince1970: 1_000_000)
        let early = await engine.healingSignals(now: start)
        XCTAssertFalse(early.contains { $0.kind == .hostPressure })
        let later = await engine.healingSignals(now: start.addingTimeInterval(HostPressureWindow.defaultWindow))
        XCTAssertEqual(later.filter { $0.kind == .hostPressure }.map(\.subject), ["cpu"])
        XCTAssertTrue(engine.hostUnderPressure)
    }

    func testTheReclaimIsDeferredWhileBusyAndRemovesWarmInstancesWhenIdle() async throws {
        let engine = makeEngine()
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        var busy = VMRecord(id: "kinhin-1700000000-aaaa0101", phase: .busy)
        busy.runtime = RuntimeID.tart.rawValue
        engine.store.upsert(busy)
        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0102"))

        do {
            _ = try await engine.reclaimIdleInstances()
            XCTFail("a busy fleet must defer the reclaim")
        } catch EngineError.healingDeferred(let reason) {
            XCTAssertTrue(reason.contains("busy"))
        }
        XCTAssertNotNil(engine.store.all.first { $0.id == "kinhin-1700000000-aaaa0102" })

        var failed = busy
        failed.phase = .failed
        engine.store.upsert(failed)
        let detail = try await engine.reclaimIdleInstances()
        XCTAssertTrue(detail.contains("kinhin-1700000000-aaaa0102"), detail)
        XCTAssertNil(engine.store.all.first { $0.id == "kinhin-1700000000-aaaa0102" })
    }

    /// A teardown in flight is not idle: the reclaim is deferred and neither signal is raised, but the idle episode
    /// (its clock and the warm pool hold) goes on.
    func testATeardownInFlightHoldsTheReclaimWithoutEndingTheIdleEpisode() async throws {
        var config = makeTestConfig()
        config.healing.idleGrace = 60
        let engine = makeEngine(config: config)
        await markQueueEmpty(engine)
        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0140"))
        let start = Date(timeIntervalSince1970: 1_000_000)
        _ = await engine.fleetIdleSignal(now: start)
        engine.idleReclaimed.withLock { $0 = true }
        var deleting = VMRecord(id: "kinhin-1700000000-aaaa0141", phase: .deleting)
        deleting.runtime = RuntimeID.tart.rawValue
        engine.store.upsert(deleting)

        let held = await engine.fleetIdleSignal(now: start.addingTimeInterval(60))
        XCTAssertNil(held)
        let canAct = await engine.idleReclaimCanAct()
        XCTAssertFalse(canAct)
        do {
            _ = try await engine.reclaimIdleInstances()
            XCTFail("a teardown in flight must defer the reclaim")
        } catch EngineError.healingDeferred {}
        let holds = await engine.idleReclaimHolds()
        XCTAssertTrue(holds)

        engine.store.remove(id: deleting.id)
        let after = await engine.fleetIdleSignal(now: start.addingTimeInterval(61))
        XCTAssertEqual(after?.kind, .fleetIdle, "the grace period did not restart")
    }

    /// A teardown that failed stays `.deleting`, possibly forever (here with a job stamp left on it): it does not keep
    /// the reclaim from running, and one that fails during the reclaim does not stop the rest of it.
    func testAFailedTeardownDoesNotBlockTheReclaim() async throws {
        let tart = FakeTart()
        let engine = makeEngine(tart: tart)
        await markQueueEmpty(engine)
        let stuck = "kinhin-1700000000-aaaa0142"
        var record = readyRecord(stuck)
        record.job = "build"
        engine.store.upsert(record)
        tart.failNext("delete", stderr: "disk busy")
        await engine.deleteVMRecord(id: stuck, reason: "test")
        XCTAssertEqual(engine.store.all.first?.phase, .deleting)
        let idle = await engine.fleetIsIdle()
        XCTAssertTrue(idle)

        let warm = ["kinhin-1700000000-aaaa0143", "kinhin-1700000000-aaaa0144"]
        for id in warm { engine.store.upsert(warmRecord(id)) }
        tart.failNext("delete", stderr: "disk busy")
        do {
            _ = try await engine.reclaimIdleInstances()
            XCTFail("the failed delete is reported")
        } catch EngineError.healingFailed(let reason) {
            XCTAssertTrue(reason.contains("removed 1 idle instance"), reason)
        }
        XCTAssertEqual(engine.store.all.count, 2, "only the two stuck records are left")
        let stillIdle = await engine.fleetIsIdle()
        XCTAssertTrue(stillIdle)

        await engine.deleteVMRecord(id: stuck, reason: "retry")
        XCTAssertFalse(engine.deletes.withLock { $0.failed.contains(stuck) }, "a removed instance is forgotten")
    }

    /// A ready instance whose runner registration is busy on the forge is not torn down: the reclaim stops, the
    /// record goes to `.busy`, and the attempt is deferred.
    func testABusyRegistrationStopsTheReclaimBeforeTeardown() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(github: github)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        let id = "kinhin-1700000000-aaaa0105"
        engine.store.upsert(readyRecord(id, account: "github"))
        github.register(name: id, busy: true)

        do {
            _ = try await engine.reclaimIdleInstances()
            XCTFail("a busy registration must stop the reclaim")
        } catch EngineError.healingDeferred(let reason) {
            XCTAssertTrue(reason.contains("took a job"), reason)
        }
        XCTAssertEqual(engine.store.all.first { $0.id == id }?.phase, .busy)
    }

    /// The fleet is idle only for the grace period before the signal is raised, and the clock restarts when work returns.
    func testTheIdleSignalWaitsForTheGracePeriod() async {
        var config = makeTestConfig()
        config.healing.idleGrace = 60
        let engine = makeEngine(config: config)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0110"))
        let start = Date(timeIntervalSince1970: 1_000_000)

        let early = await engine.healingSignals(now: start)
        XCTAssertFalse(early.contains { $0.kind == .fleetIdle })
        let later = await engine.healingSignals(now: start.addingTimeInterval(60))
        XCTAssertTrue(later.contains { $0.kind == .fleetIdle })
    }

    /// A leftover VM no record tracks is removed by the reclaim, and a VM a record tracks is left to the records. An
    /// image-bake scratch VM is never touched: the bake that owns it may still be running in another process.
    func testTheReclaimRemovesLeftoverVMsButNotTrackedOnes() async throws {
        let tart = FakeTart()
        let leftover = "kinhin-1700000000-aaaa0199"
        let tracked = "kinhin-1700000000-aaaa0198"
        let scratch = ImagePreparer.scratchPrefix + "1700000000"
        for name in [leftover, tracked, scratch] {
            tart.vms[name] = TartVM(name: name, source: "tahoe-base", status: "stopped")
        }
        let engine = makeEngine(tart: tart)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        // A record the reclaim cannot take (its teardown failed) still owns its VM.
        var record = VMRecord(id: tracked, phase: .deleting)
        record.runtime = RuntimeID.tart.rawValue
        engine.store.upsert(record)
        engine.deletes.withLock { _ = $0.failed.insert(tracked) }

        let detail = try await engine.reclaimIdleInstances()
        XCTAssertTrue(detail.contains(leftover), detail)
        XCTAssertNil(tart.vms[leftover])
        XCTAssertNotNil(tart.vms[tracked], "a VM a record tracks is not a leftover")
        XCTAssertNotNil(tart.vms[scratch], "a bake's scratch VM is not the reclaim's to delete")
        XCTAssertFalse(tart.deleteCalls.contains(tracked))
    }

    /// Only generated instance names are leftovers: a benchmark VM (a benchmark in another process may be using it)
    /// and a VM named by hand under the `kinhin-` prefix are kept.
    func testTheReclaimKeepsBenchmarkAndHandNamedVMs() async throws {
        let tart = FakeTart()
        let bench = BenchmarkNaming.instanceName(runShort: "1a2b3c4d", index: 0)
        let handNamed = InstanceNaming.prefix + "my-runner"
        let leftover = "kinhin-1700000000-aaaa0196"
        for name in [bench, handNamed, leftover] {
            tart.vms[name] = TartVM(name: name, source: "tahoe-base", status: "stopped")
        }
        let engine = makeEngine(tart: tart)
        await markQueueEmpty(engine)

        let detail = try await engine.reclaimIdleInstances()
        XCTAssertTrue(detail.contains(leftover), detail)
        XCTAssertNotNil(tart.vms[bench], "a benchmark VM is not a leftover")
        XCTAssertNotNil(tart.vms[handNamed], "a hand-named VM is not a leftover")
        XCTAssertFalse(tart.deleteCalls.contains(bench))
    }

    /// A cancelled stop of a leftover VM ends the reclaim: the delete after it does not run.
    func testACancelledLeftoverStopIsNotSwallowed() async throws {
        let tart = FakeTart()
        let leftover = "kinhin-1700000000-aaaa0197"
        tart.vms[leftover] = TartVM(name: leftover, source: "tahoe-base", status: "running")
        let engine = makeEngine(tart: tart)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        tart.blockNextStop()
        let reclaim = Task { try await engine.reclaimIdleInstances() }
        await tart.waitUntilStopParked()
        tart.releaseStop(throwing: CancellationError())
        do {
            _ = try await reclaim.value
            XCTFail("a cancelled stop must end the reclaim")
        } catch is CancellationError {}
        XCTAssertNotNil(tart.vms[leftover])
        XCTAssertFalse(tart.deleteCalls.contains(leftover))
    }

    /// A configured account with no attached forge has no queue read at all, which is not an empty queue.
    func testADetachedAccountIsNeverIdle() async {
        var config = makeTestConfig()
        config.accounts.append(AccountConfig(name: "work", forge: .github, scope: "acme/other"))
        let engine = makeEngine(config: config)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        let idle = await engine.fleetIsIdle()
        XCTAssertFalse(idle)
    }

    /// A persistent runner stays `.ready` while it works: the job the forge attributes to it keeps the fleet busy.
    func testARunningJobOnAReadyRecordIsNotIdle() async {
        let engine = makeEngine()
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        var record = VMRecord(id: "kinhin-1700000000-aaaa0130", phase: .ready)
        record.runtime = RuntimeID.tart.rawValue
        record.job = "build"
        engine.store.upsert(record)
        let busy = await engine.fleetIsIdle()
        XCTAssertFalse(busy)
        record.job = nil
        engine.store.upsert(record)
        let idle = await engine.fleetIsIdle()
        XCTAssertTrue(idle)
    }

    /// Once nothing is left to reclaim the idle clock restarts, so a later instance waits a grace period of its own.
    func testTheIdleClockRestartsOnceNothingIsLeftToReclaim() async {
        var config = makeTestConfig()
        config.healing.idleGrace = 60
        let engine = makeEngine(config: config)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        let start = Date(timeIntervalSince1970: 1_000_000)
        _ = await engine.fleetIdleSignal(now: start)
        let empty = await engine.fleetIdleSignal(now: start.addingTimeInterval(60))
        XCTAssertNil(empty)
        XCTAssertNil(engine.idleSince.withLock { $0 }, "an episode with nothing to reclaim is over")

        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0131"))
        let fresh = await engine.fleetIdleSignal(now: start.addingTimeInterval(61))
        XCTAssertNil(fresh, "a new episode waits its own grace period")
        let later = await engine.fleetIdleSignal(now: start.addingTimeInterval(121))
        XCTAssertEqual(later?.kind, .fleetIdle)
    }

    /// After the reclaim removed warm instances, the warm pool is not refilled while the fleet stays idle, and the
    /// hold ends when work returns.
    func testTheWarmPoolIsNotRefilledBehindAReclaim() async throws {
        var config = makeTestConfig()
        config.warmPool = 1
        let engine = makeEngine(config: config)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date()
        }
        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0132"))
        _ = try await engine.reclaimIdleInstances()
        XCTAssertTrue(engine.store.all.isEmpty)

        await engine.topUpWarmPool(["": 1], diskBlocked: false)
        XCTAssertTrue(engine.store.all.isEmpty, "the reclaim's work is not undone while the fleet is idle")

        await engine.statusBox.modify {
            $0.queuedJobs = [FleetJobsReport.Entry(name: "build", forge: "github")]
        }
        let holds = await engine.idleReclaimHolds()
        XCTAssertFalse(holds, "work returning ends the hold")
        XCTAssertFalse(engine.idleReclaimed.withLock { $0 })
    }

    /// A classic persistent runner the scale-down check set `.busy` has no exit watch: once the forge shows its
    /// runner idle, a reconcile pass puts it back to `.ready`, so the fleet can read as idle again.
    func testAnUnwatchedBusyRecordReturnsToReadyOnceItsRunnerIsIdle() async {
        let github = FakeGitHub()
        var config = makeTestConfig()
        config.vm.ephemeral = false
        let engine = makeEngine(config: config, github: github)
        let id = "kinhin-1700000000-aaaa0133"
        var record = VMRecord(id: id, phase: .busy)
        record.runtime = RuntimeID.tart.rawValue
        record.platform = "github"
        engine.store.upsert(record)
        github.register(name: id, busy: true)

        await engine.recoverIdleBusyRecords()
        XCTAssertEqual(engine.store.all.first { $0.id == id }?.phase, .busy, "a busy runner keeps its record busy")

        github.deregister(name: id)
        github.register(name: id, busy: false)
        engine.runnerDirectory.invalidate(account: "github")
        await engine.recoverIdleBusyRecords()
        XCTAssertEqual(engine.store.all.first { $0.id == id }?.phase, .ready)
    }

    /// A pooled instance left `.busy` goes back to `.warm`, not `.ready`, once no runner of it is busy.
    func testAPooledRecordLeftBusyReturnsToWarm() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(github: github)
        let id = "kinhin-1700000000-aaaa0134"
        var warm = warmRecord(id)
        warm.pooled = true
        warm.phase = .busy
        engine.store.upsert(warm)
        github.register(name: id, busy: true)
        await engine.recoverIdleBusyRecords()
        XCTAssertEqual(engine.store.all.first { $0.id == id }?.phase, .busy)

        github.deregister(name: id)
        engine.runnerDirectory.invalidate(account: "github")
        await engine.recoverIdleBusyRecords()
        XCTAssertEqual(engine.store.all.first { $0.id == id }?.phase, .warm)
    }

    /// Under host pressure, only running work holds new instances: queued-only demand is not blocked.
    func testOnlyRunningWorkCountsForThePressureHold() {
        let engine = makeEngine()
        var ready = VMRecord(id: "kinhin-1700000000-aaaa0135", phase: .ready)
        ready.runtime = RuntimeID.tart.rawValue
        engine.store.upsert(ready)
        XCTAssertFalse(engine.workIsRunning)
        ready.phase = .busy
        engine.store.upsert(ready)
        XCTAssertTrue(engine.workIsRunning)
    }

    /// An instance the reclaim holds is not scheduled for teardown by a reconcile pass, until the reclaim releases it.
    func testAReservedInstanceIsNotScheduledForTeardown() {
        let engine = makeEngine()
        let id = "kinhin-1700000000-aaaa0120"
        engine.store.upsert(warmRecord(id))
        XCTAssertNotNil(engine.reserveForReclaim(id))
        XCTAssertFalse(engine.scheduleDelete(id: id, reason: "retrying failed teardown"))
        engine.releaseReclaim(id)
        XCTAssertTrue(engine.scheduleDelete(id: id, reason: "retrying failed teardown"))
    }

    func testAStaleOrFailedQueueReadIsNeverIdle() async {
        let engine = makeEngine()
        var warm = warmRecord("kinhin-1700000000-aaaa0103")
        warm.runtime = RuntimeID.tart.rawValue
        engine.store.upsert(warm)
        await engine.statusBox.modify {
            $0.queuedJobs = []
            $0.queuePolledAt = Date().addingTimeInterval(-3600)
        }
        let stale = await engine.fleetIsIdle()
        XCTAssertFalse(stale)
        await engine.statusBox.modify {
            $0.queuePolledAt = Date()
            $0.setAlert("queue:work", "503")
        }
        let failed = await engine.fleetIsIdle()
        XCTAssertFalse(failed)
    }

    // MARK: - Teardown and alerts

    func testAFailedTeardownIsAStuckTeardownSignal() async {
        let engine = makeEngine()
        var record = VMRecord(id: "kinhin-1700000000-aaaa0006", phase: .deleting)
        record.error = "teardown failed: tart delete exited 1"
        engine.store.upsert(record)

        let signals = await engine.healingSignals(now: Date())
        XCTAssertEqual(signals.map(\.kind), [.teardownStuck])
    }

    func testAlertsBecomeSignals() {
        func signal(_ source: String, _ message: String) -> HealingSignal? {
            FleetEngine.healingSignal(fromAlert: FleetStatusAlert(source: source, message: message))
        }
        XCTAssertEqual(signal("disk", "full")?.kind, .diskPressure)
        XCTAssertEqual(signal("account:work", "connection refused")?.subject, "work")
        XCTAssertNil(signal("account:work", "connection refused")?.evidence)
        XCTAssertEqual(signal("account:work", "HTTP 401 Bad credentials")?.evidence, .authRejected)
        XCTAssertNil(signal("account:work", "timed out fetching registration token")?.evidence)
        XCTAssertNil(signal("account:work", "cannot reach 10.0.0.1:14031")?.evidence)
        XCTAssertNil(signal("account:work", "HTTP 403 rate limit exceeded")?.evidence)
        XCTAssertEqual(signal("account:work", "HTTP 403 Forbidden")?.evidence, .authRejected)
        XCTAssertEqual(signal("queue:gitea", "503")?.kind, .queueUnreadable)
        XCTAssertEqual(signal("reconcile", "boom")?.kind, .reconcileFailing)
        XCTAssertEqual(signal("credentials:work", "missing")?.kind, .credentials)
        XCTAssertEqual(signal("credentials:work", "missing")?.subject, "work")
        XCTAssertNil(signal("orphans", "x"), "the orphan sweep heals itself")
        XCTAssertNil(signal("spawn-backoff", "x"), "read from the backoff itself")
        XCTAssertNil(signal("healing", "x"))
    }

    func testDiskPressurePrunesTheCacheThroughTheHost() async throws {
        let pruned = Mutex(0)
        var host = HealingHostActions.inert
        host.pruneToolchainCache = { _ in
            pruned.withLock { $0 += 1 }
            return "freed 10 MB"
        }
        var config = makeTestConfig()
        config.toolchainCache = KinhinConfig.ToolchainCacheConfig(autoPrune: true)
        let engine = makeEngine(config: config, host: host)
        await engine.statusBox.modify { $0.setAlert("disk", "disk pressure: 3 GB free") }

        await engine.healing.pass(actions: engine)

        XCTAssertEqual(pruned.withLock { $0 }, 1)
        let snapshot = await engine.healingStatus()
        XCTAssertEqual(snapshot.events.first?.detail, "freed 10 MB")
    }

    func testDiskPressurePrunesTartsCacheThroughTheHostWithoutToolchainAutoPrune() async throws {
        let pruned = Mutex(0)
        var host = HealingHostActions.inert
        host.pruneTartCache = { config in
            pruned.withLock { $0 += 1 }
            return "pruned Tart's OCI cache (budget 10 GB)"
        }
        var config = makeTestConfig()
        // auto_prune defaults to on when unset: turn the toolchain prune off so only Tart's cache is offered.
        config.toolchainCache = KinhinConfig.ToolchainCacheConfig(autoPrune: false)
        config.tartCache = KinhinConfig.TartCacheConfig(maxGB: 10)
        let engine = makeEngine(config: config, host: host)
        await engine.statusBox.modify { $0.setAlert("disk", "disk pressure: 3 GB free") }

        await engine.healing.pass(actions: engine)

        XCTAssertEqual(pruned.withLock { $0 }, 1)
        let snapshot = await engine.healingStatus()
        XCTAssertEqual(snapshot.events.first?.remediation?.kind, .pruneTartCache)
        XCTAssertEqual(snapshot.events.first?.detail, "pruned Tart's OCI cache (budget 10 GB)")
    }

    // MARK: - Spawn failures

    func testATimedOutTartProbeSuggestsNoReinstall() async throws {
        var host = HealingHostActions.inert
        host.tartHealth = { _ in .timedOut }
        let engine = makeEngine(host: host)
        engine.noteSpawnFailure(runtime: .tart, reason: "slow")
        engine.noteSpawnFailure(runtime: .tart, reason: "slow")

        let signals = await engine.healingSignals(now: Date())
        let spawn = try XCTUnwrap(signals.first { $0.kind == .spawnFailures })
        XCTAssertNil(spawn.evidence)
    }

    func testSpawnFailuresCarryTheTartHealthProbe() async throws {
        var host = HealingHostActions.inert
        host.tartHealth = { _ in .killedOnLaunch }
        let engine = makeEngine(host: host)
        engine.noteSpawnFailure(runtime: .tart, reason: "exit 137")
        engine.noteSpawnFailure(runtime: .tart, reason: "exit 137")

        let signals = await engine.healingSignals(now: Date())
        let spawn = try XCTUnwrap(signals.first { $0.kind == .spawnFailures })
        XCTAssertEqual(spawn.subject, "tart")
        XCTAssertEqual(spawn.evidence, .tartKilledOnLaunch)

        await engine.healing.pass(actions: engine)
        let snapshot = await engine.healingStatus()
        XCTAssertEqual(snapshot.pending.first?.remediation?.kind, .repairTart, "a reinstall waits for approval")
        let status = await engine.status(includeUsage: false)
        XCTAssertEqual(status.alerts?.contains { $0.source == "healing" }, true)
    }

    func testOneFailureIsNotYetAProblem() async {
        let engine = makeEngine()
        engine.noteSpawnFailure(runtime: .tart, reason: "exit 1")
        let signals = await engine.healingSignals(now: Date())
        XCTAssertFalse(signals.contains { $0.kind == .spawnFailures })
    }

    func testApprovingARepairRunsItAndClearsTheAlert() async throws {
        let repaired = Mutex(false)
        var host = HealingHostActions.inert
        host.tartHealth = { _ in .broken("exit 1") }
        host.repairTart = { _ in
            repaired.withLock { $0 = true }
            return "reinstalled tart"
        }
        let engine = makeEngine(host: host)
        engine.noteSpawnFailure(runtime: .tart, reason: "exit 1")
        engine.noteSpawnFailure(runtime: .tart, reason: "exit 1")
        await engine.healing.pass(actions: engine)
        let pending = await engine.healingStatus().pending
        let id = try XCTUnwrap(pending.first?.id)

        try await engine.approveHealing(id: id)
        try await waitUntil(timeout: 5) { await engine.healingStatus().events.first?.outcome == .succeeded }

        XCTAssertTrue(repaired.withLock { $0 })
        let status = await engine.status(includeUsage: false)
        XCTAssertNil(status.alerts?.first { $0.source == "healing" })
    }

    // MARK: - Setup checks

    func testFailingSetupChecksBecomeSignalsOnlyForRuntimesAndImages() async {
        var host = HealingHostActions.inert
        host.setupChecks = { _ in
            [
                SetupCheckResult(
                    id: "container-cli", title: "Apple container", ok: false, detail: "stopped",
                    action: "start_container_system"),
                SetupCheckResult(id: "config", title: "Config", ok: false, detail: "bad", action: "edit_config"),
                SetupCheckResult(id: "docker-cli", title: "Docker", ok: true, detail: "ok", action: nil),
            ]
        }
        let engine = makeEngine(host: host)
        let signals = await engine.healingSignals(now: Date())
        XCTAssertEqual(signals.map(\.subject), ["container-cli"])
        XCTAssertEqual(signals.first?.setupAction, "start_container_system")
    }

    func testTheSetupChecklistOnlyRunsAgainWhileItMatters() async {
        let runs = Mutex(0)
        let failing = Mutex(false)
        var host = HealingHostActions.inert
        host.setupChecks = { _ in
            runs.withLock { $0 += 1 }
            guard failing.withLock({ $0 }) else { return [] }
            return [
                SetupCheckResult(
                    id: "docker-cli", title: "Docker", ok: false, detail: "missing", action: "install_docker")
            ]
        }
        let engine = makeEngine(host: host)  // probeTTL 0: any rerun is the refresh rule's choice
        for _ in 0..<3 { _ = await engine.healingSignals(now: Date()) }
        XCTAssertEqual(runs.withLock { $0 }, 1, "a healthy checklist is not re-run on an idle fleet")

        let broken = makeEngine(host: host)
        failing.withLock { $0 = true }
        runs.withLock { $0 = 0 }
        for _ in 0..<3 { _ = await broken.healingSignals(now: Date()) }
        XCTAssertEqual(runs.withLock { $0 }, 3, "while it reports problems it is re-run to see them fixed")

        let backoff = makeEngine(host: host)
        failing.withLock { $0 = false }
        runs.withLock { $0 = 0 }
        _ = await backoff.healingSignals(now: Date())
        backoff.noteSpawnFailure(runtime: .docker, reason: "exit 1")
        backoff.noteSpawnFailure(runtime: .docker, reason: "exit 1")
        _ = await backoff.healingSignals(now: Date())
        XCTAssertEqual(runs.withLock { $0 }, 2, "runners failing to start re-run it to learn why")
    }

    func testTartChecksOnlyCountWhenTheFleetRunsTart() async {
        var host = HealingHostActions.inert
        host.setupChecks = { _ in
            [SetupCheckResult(id: "tart", title: "Tart", ok: false, detail: "not installed", action: "install_tart")]
        }
        let tartFleet = makeEngine(host: host)
        let tartSignals = await tartFleet.healingSignals(now: Date())
        XCTAssertEqual(tartSignals.map(\.subject), ["tart"])

        var docker = makeTestConfig()
        docker.docker = KinhinConfig.DockerForgeConfig(image: "kinhin-ci-linux")
        let dockerFleet = makeEngine(config: docker, host: host)
        XCTAssertFalse(dockerFleet.tartInUse)
        let dockerSignals = await dockerFleet.healingSignals(now: Date())
        XCTAssertTrue(dockerSignals.isEmpty, "a Docker fleet is not asked to install tart")
    }

    // MARK: - Fixes

    func testManualFixesAreNeverPerformed() async {
        let engine = makeEngine()
        for kind in Remediation.Kind.allCases where kind.tier == .manual {
            do {
                _ = try await engine.perform(Remediation(kind, subject: "x"))
                XCTFail("\(kind) ran")
            } catch {}
        }
    }

    func testTheJournalSurvivesARestart() async throws {
        let store = makeTestStore()
        let first = makeEngine(store: store)
        first.store.upsert(warmRecord("kinhin-1700000000-aaaa0007"))
        await first.sweepUnwatchedRecords()
        await first.settleDeletes()

        let second = makeEngine(store: FleetStore(directory: store.directory))
        let events = second.healing.snapshot(advisorName: nil).events
        XCTAssertEqual(events.first?.remediation?.kind, .recycleInstance)
    }

    func testFleetStatusCarriesTheSnapshot() async throws {
        let engine = makeEngine()
        engine.store.upsert(warmRecord("kinhin-1700000000-aaaa0008"))
        await engine.sweepUnwatchedRecords()
        await engine.healing.pass(actions: engine)

        let status = await engine.status(includeUsage: false)
        let decoded = try JSONDecoder().decode(FleetStatus.self, from: JSONEncoder().encode(status))
        XCTAssertEqual(decoded.healing?.events.count, 1)
    }

    func testAStatusFromAnOlderDaemonDecodesWithoutHealing() throws {
        var status = FleetStatus()
        status.healing = nil
        let decoded = try JSONDecoder().decode(FleetStatus.self, from: JSONEncoder().encode(status))
        XCTAssertNil(decoded.healing)
    }
}
