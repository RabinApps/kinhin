import XCTest

@testable import KinhinKit

final class TaskSchedulerTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC") ?? .current

    private struct Rig {
        var scheduler: TaskScheduler
        var store: TaskStore
        var clock: TestClock
        var executor: FakeTaskExecutor
        var alerts: Locked<[[String]]>
    }

    private func rig(
        _ tasks: [TaskDefinition], start: String = "2026-06-10T12:00:00Z",
        executor: FakeTaskExecutor = FakeTaskExecutor(),
        store: TaskStore? = nil, clock: TestClock? = nil
    ) -> Rig {
        let store = store ?? TaskStore(root: TaskTestDates.temporaryDirectory(), historyLimit: 50)
        let clock = clock ?? TestClock(TaskTestDates.utc(start))
        let alerts = Locked<[[String]]>([])
        let runner = TaskRunner(
            executor: executor, store: store, secrets: FakeTaskSecrets(), now: { clock.now },
            sleep: { seconds in if seconds > 0 { try await Task.sleep(for: .seconds(seconds)) } },
            retryDelay: { _ in 0 })
        let scheduler = TaskScheduler(
            definitions: { tasks }, store: store, runner: runner, now: { clock.now },
            alerts: { list in alerts.withLock { $0.append(list.map(\.source).sorted()) } })
        return Rig(scheduler: scheduler, store: store, clock: clock, executor: executor, alerts: alerts)
    }

    private func hourly(
        _ name: String = "t", concurrency: TaskConcurrency = .forbid, missed: TaskMissedPolicy = .skip,
        notify: Bool = true
    ) throws -> TaskDefinition {
        TaskDefinition(
            name: name, run: "x", schedule: .cron(try CronExpression("0 * * * *"), timeZone: utc), isolation: .none,
            concurrency: concurrency, missed: missed, notify: notify)
    }

    private func runs(_ rig: Rig, _ name: String = "t") async -> [TaskRunRecord] {
        await rig.store.history(of: name)
    }

    // MARK: - Scheduling

    func testRunsASlotWhenItComesDueAndSchedulesTheNext() async throws {
        let rig = rig([try hourly()])
        await rig.scheduler.tick()
        XCTAssertTrue(rig.executor.requests.isEmpty, "nothing is due at 12:00:00 sharp's first look")
        let first = await rig.store.scheduleStates()["t"]
        XCTAssertEqual(first?.nextRun, TaskTestDates.utc("2026-06-10T13:00:00Z"))

        rig.clock.set(TaskTestDates.utc("2026-06-10T13:00:03Z"))
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        let history = await runs(rig)
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.trigger, .schedule)
        XCTAssertEqual(history.first?.scheduledFor, TaskTestDates.utc("2026-06-10T13:00:00Z"))
        let state = await rig.store.scheduleStates()["t"]
        XCTAssertEqual(state?.nextRun, TaskTestDates.utc("2026-06-10T14:00:00Z"))
        XCTAssertEqual(state?.lastStatus, .succeeded)
    }

    func testTickReturnsHowLongToSleep() async throws {
        let rig = rig([try hourly()])
        let wait = await rig.scheduler.tick()
        XCTAssertEqual(wait, 5)  // the tick interval caps a long wait
        rig.clock.set(TaskTestDates.utc("2026-06-10T12:59:58Z"))
        let soon = await rig.scheduler.tick()
        XCTAssertEqual(soon, 2)
    }

    func testAdHocTasksNeverRunOnTheirOwn() async throws {
        let rig = rig([TaskDefinition(name: "adhoc", run: "x", isolation: .none)])
        await rig.scheduler.tick()
        rig.clock.advance(86_400 * 3)
        await rig.scheduler.tick()
        XCTAssertTrue(rig.executor.requests.isEmpty)
    }

    func testAnEditedScheduleIsRecomputedFromNow() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
        let first = rig([try hourly()], store: store, clock: clock)
        await first.scheduler.tick()
        var edited = try hourly()
        edited.schedule = .every(7_200)
        let second = rig([edited], store: store, clock: clock)
        await second.scheduler.tick()
        let state = await store.scheduleStates()["t"]
        XCTAssertEqual(state?.nextRun, TaskTestDates.utc("2026-06-10T14:00:00Z"))
    }

    func testDisabledTasksSkipTheirSlotsQuietly() async throws {
        let rig = rig([try hourly()])
        await rig.scheduler.tick()
        try await rig.store.setEnabled("t", false)
        rig.clock.set(TaskTestDates.utc("2026-06-10T13:00:03Z"))
        await rig.scheduler.tick()
        XCTAssertTrue(rig.executor.requests.isEmpty)
        let history = await runs(rig)
        XCTAssertTrue(history.isEmpty, "a disabled task leaves no noise in its history")
        let state = await rig.store.scheduleStates()["t"]
        XCTAssertEqual(state?.nextRun, TaskTestDates.utc("2026-06-10T14:00:00Z"))
        try await rig.store.setEnabled("t", true)
        rig.clock.set(TaskTestDates.utc("2026-06-10T14:00:03Z"))
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1)
    }

    // MARK: - Missed slots

    private func sleepThroughSlots(_ policy: TaskMissedPolicy) async throws -> Rig {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
        let before = rig([try hourly(missed: policy)], store: store, clock: clock)
        await before.scheduler.tick()
        // The daemon stops; the Mac sleeps through 13:00, 14:00 and 15:00; a new daemon starts at 15:30.
        clock.set(TaskTestDates.utc("2026-06-10T15:30:00Z"))
        let after = rig([try hourly(missed: policy)], store: store, clock: clock)
        await after.scheduler.tick()
        await after.scheduler.waitForRuns()
        return after
    }

    func testMissedSkipRecordsTheMissAndDoesNotRun() async throws {
        let rig = try await sleepThroughSlots(.skip)
        XCTAssertTrue(rig.executor.requests.isEmpty)
        let history = await runs(rig)
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.status, .missed)
        XCTAssertTrue(try XCTUnwrap(history.first?.message).contains("missed 3 scheduled runs"))
        let state = await rig.store.scheduleStates()["t"]
        XCTAssertEqual(state?.nextRun, TaskTestDates.utc("2026-06-10T16:00:00Z"))
        XCTAssertEqual(rig.alerts.withLock { $0.last }, ["task:t"])
    }

    func testMissedRunOnceRunsExactlyOnceNowAndKeepsTheCadence() async throws {
        let rig = try await sleepThroughSlots(.runOnce)
        XCTAssertEqual(rig.executor.requests.count, 1)
        let history = await runs(rig)
        XCTAssertEqual(history.first?.trigger, .catchUp)
        XCTAssertEqual(history.first?.status, .succeeded)
        let state = await rig.store.scheduleStates()["t"]
        XCTAssertEqual(state?.nextRun, TaskTestDates.utc("2026-06-10T16:00:00Z"))
        XCTAssertEqual(rig.alerts.withLock { $0.last }, [])
    }

    func testASlotJustUnderTheGraceIsNotMissed() async throws {
        let rig = rig([try hourly(missed: .skip)])
        await rig.scheduler.tick()
        rig.clock.set(TaskTestDates.utc("2026-06-10T13:01:30Z"))  // 90 s late, grace is 120 s
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1)
    }

    // MARK: - Concurrency

    private func twoSlotsWhileFirstRuns(_ concurrency: TaskConcurrency) async throws -> Rig {
        let rig = rig([try hourly(concurrency: concurrency)], executor: FakeTaskExecutor(.init(holds: true), .init()))
        await rig.scheduler.tick()
        rig.clock.set(TaskTestDates.utc("2026-06-10T13:00:01Z"))
        await rig.scheduler.tick()
        while rig.executor.requests.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        rig.clock.set(TaskTestDates.utc("2026-06-10T14:00:01Z"))
        await rig.scheduler.tick()
        return rig
    }

    func testForbidSkipsTheSlotWhileARunIsGoing() async throws {
        let rig = try await twoSlotsWhileFirstRuns(.forbid)
        XCTAssertEqual(rig.executor.requests.count, 1)
        let skipped = await runs(rig).filter { $0.status == .skipped }
        XCTAssertEqual(skipped.count, 1)
        XCTAssertTrue(try XCTUnwrap(skipped.first?.message).contains("concurrency: forbid"))
        rig.executor.release()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1, "a skipped slot is not run later")
    }

    func testQueueRunsTheHeldSlotWhenTheCurrentRunEnds() async throws {
        let rig = try await twoSlotsWhileFirstRuns(.queue)
        XCTAssertEqual(rig.executor.requests.count, 1)
        rig.executor.release()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 2)
        let finished = await runs(rig).filter { $0.status == .succeeded }
        XCTAssertEqual(finished.count, 2)
    }

    func testPausingATaskDropsItsQueuedScheduledRun() async throws {
        let rig = try await twoSlotsWhileFirstRuns(.queue)
        try await rig.store.setEnabled("t", false)
        rig.executor.release()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1)
    }

    func testPausingATaskKeepsARunAskedForByHand() async throws {
        let rig = try await twoSlotsWhileFirstRuns(.queue)
        try await rig.scheduler.runNow("t")
        try await rig.store.setEnabled("t", false)
        rig.executor.release()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 2)
        let triggers = await runs(rig).filter { $0.status == .succeeded }.map(\.trigger)
        XCTAssertEqual(triggers.filter { $0 == .manual }.count, 1)
    }

    func testAllowStartsAnotherRunBesideTheFirst() async throws {
        let rig = try await twoSlotsWhileFirstRuns(.allow)
        while rig.executor.requests.count < 2 { try await Task.sleep(for: .milliseconds(5)) }
        let running = await rig.scheduler.runningTaskNames
        XCTAssertEqual(running, ["t"])
        rig.executor.release()
        await rig.scheduler.waitForRuns()
    }

    func testQueueIsBounded() async throws {
        var settings = TaskScheduler.Settings()
        settings.maxQueued = 1
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
        let executor = FakeTaskExecutor(.init(holds: true), .init())
        let runner = TaskRunner(
            executor: executor, store: store, secrets: FakeTaskSecrets(), now: { clock.now },
            sleep: { _ in try await Task.sleep(for: .seconds(3_600)) }, retryDelay: { _ in 0 })
        let task = try hourly(concurrency: .queue)
        let scheduler = TaskScheduler(
            definitions: { [task] }, store: store, runner: runner, now: { clock.now }, settings: settings)
        await scheduler.tick()
        for hour in 13...16 {
            clock.set(TaskTestDates.utc("2026-06-10T\(hour):00:01Z"))
            await scheduler.tick()
            if hour == 13 { while executor.requests.isEmpty { try await Task.sleep(for: .milliseconds(5)) } }
        }
        let skipped = await store.history(of: "t").filter { $0.status == .skipped }
        XCTAssertEqual(skipped.count, 2)
        executor.release()
        await scheduler.waitForRuns()
    }

    // MARK: - Drain

    func testADrainHoldsADueSlotForTheNextDaemon() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
        let old = rig([try hourly()], store: store, clock: clock)
        await old.scheduler.tick()
        await old.scheduler.setDraining(true)
        clock.set(TaskTestDates.utc("2026-06-10T13:00:03Z"))
        await old.scheduler.tick()
        await old.scheduler.waitForRuns()
        XCTAssertTrue(old.executor.requests.isEmpty)
        let advanced = await store.scheduleStates()["t"]?.nextRun
        XCTAssertEqual(advanced, TaskTestDates.utc("2026-06-10T14:00:00Z"))

        // Far past `missedGrace`: a held slot is still run, not recorded as missed.
        clock.set(TaskTestDates.utc("2026-06-10T13:20:00Z"))
        let new = rig([try hourly()], store: store, clock: clock)
        await new.scheduler.tick()
        await new.scheduler.waitForRuns()
        let history = await runs(new)
        XCTAssertEqual(history.map(\.status), [.succeeded])
        XCTAssertEqual(history.first?.scheduledFor, TaskTestDates.utc("2026-06-10T13:00:00Z"))
        let left = await store.queuedRuns()
        XCTAssertTrue(left.isEmpty)
    }

    func testLiftingADrainStartsWhatItHeldAndForbidHoldsOnlyOne() async throws {
        let rig = rig([try hourly()])
        await rig.scheduler.tick()
        await rig.scheduler.setDraining(true)
        for hour in [13, 14] {
            rig.clock.set(TaskTestDates.utc("2026-06-10T\(hour):00:01Z"))
            await rig.scheduler.tick()
        }
        let skipped = await runs(rig).filter { $0.status == .skipped }
        XCTAssertEqual(skipped.count, 1)
        await rig.scheduler.setDraining(false)
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1)
    }

    func testPausingATaskDropsTheRunADrainHeld() async throws {
        let rig = rig([try hourly()])
        await rig.scheduler.tick()
        await rig.scheduler.setDraining(true)
        rig.clock.set(TaskTestDates.utc("2026-06-10T13:00:01Z"))
        await rig.scheduler.tick()
        try await rig.store.setEnabled("t", false)
        await rig.scheduler.setDraining(false)
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        XCTAssertTrue(rig.executor.requests.isEmpty)
    }

    /// The daemon can stop after a held run reaches `queue.json` but before `schedule.json` says its slot is taken.
    func testASlotAlreadyHeldInTheQueueIsNotRunTwice() async throws {
        for missed in [TaskMissedPolicy.skip, .runOnce] {
            let store = TaskStore(root: TaskTestDates.temporaryDirectory())
            let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
            let task = try hourly(concurrency: .queue, missed: missed)
            let old = rig([task], store: store, clock: clock)
            await old.scheduler.tick()
            let before = await store.scheduleStates()
            await old.scheduler.setDraining(true)
            // On time for one policy, a catch-up for the other.
            clock.set(TaskTestDates.utc(missed == .skip ? "2026-06-10T13:00:03Z" : "2026-06-10T13:30:00Z"))
            await old.scheduler.tick()
            try await store.saveScheduleStates(before)

            let new = rig([task], store: store, clock: clock)
            for _ in 0..<2 {
                await new.scheduler.tick()
                await new.scheduler.waitForRuns()
            }
            XCTAssertEqual(new.executor.requests.count, 1, "\(missed)")
            let next = await store.scheduleStates()["t"]?.nextRun
            XCTAssertEqual(next, TaskTestDates.utc("2026-06-10T14:00:00Z"), "\(missed)")
        }
    }

    func testADrainLeavesRunRequestsOnDisk() async throws {
        let rig = rig([TaskDefinition(name: "adhoc", run: "x", isolation: .none)])
        await rig.scheduler.setDraining(true)
        try await rig.store.enqueueTrigger(task: "adhoc")
        await rig.scheduler.tick()
        XCTAssertTrue(rig.executor.requests.isEmpty)
        await rig.scheduler.setDraining(false)
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1)
    }

    func testADrainNobodyRenewsLapses() async throws {
        let rig = rig([TaskDefinition(name: "adhoc", run: "x", isolation: .none)])
        await rig.scheduler.setDraining(true, lease: .zero)
        try await rig.scheduler.runNow("adhoc")
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1)
    }

    func testARunEndingDuringADrainLeavesTheQueueSaved() async throws {
        let rig = try await twoSlotsWhileFirstRuns(.queue)
        await rig.scheduler.setDraining(true)
        let busy = await rig.scheduler.runningCount
        XCTAssertEqual(busy, 1)
        rig.executor.release()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.executor.requests.count, 1)
        let idle = await rig.scheduler.runningCount
        XCTAssertEqual(idle, 0)
        let queued = await rig.store.queuedRuns()
        XCTAssertEqual(queued["t"]?.map(\.scheduledFor), [TaskTestDates.utc("2026-06-10T14:00:00Z")])
    }

    func testCancellingRunsRecordsThemAndStartsNothingBehind() async throws {
        let rig = try await twoSlotsWhileFirstRuns(.queue)
        await rig.scheduler.setDraining(true)
        await rig.scheduler.cancelRuns()
        let running = await rig.scheduler.runningCount
        XCTAssertEqual(running, 0)
        XCTAssertEqual(rig.executor.requests.count, 1)
        let statuses = await runs(rig).map(\.status)
        XCTAssertEqual(statuses, [.cancelled])
        let queued = await rig.store.queuedRuns()
        XCTAssertEqual(queued["t"]?.count, 1)
    }

    // MARK: - Leftovers

    func testLeftoversAreSweptOnTheFirstTickAndThenAtTheInterval() async throws {
        let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let runner = TaskRunner(executor: FakeTaskExecutor(), store: store, secrets: FakeTaskSecrets())
        let swept = Locked(0)
        let scheduler = TaskScheduler(
            definitions: { [] }, store: store, runner: runner, now: { clock.now },
            sweep: { swept.withLock { $0 += 1 } })
        await scheduler.tick()
        await scheduler.waitForSweep()
        await scheduler.tick()
        await scheduler.waitForSweep()
        XCTAssertEqual(swept.withLock { $0 }, 1)
        clock.set(TaskTestDates.utc("2026-06-10T12:01:00Z"))
        await scheduler.tick()
        await scheduler.waitForSweep()
        XCTAssertEqual(swept.withLock { $0 }, 2)
    }

    // MARK: - Manual runs

    func testTriggerFilesStartRunsAndUnknownOnesAreIgnored() async throws {
        let rig = rig([TaskDefinition(name: "adhoc", run: "x", isolation: .none)])
        try await rig.store.enqueueTrigger(task: "adhoc")
        try await rig.store.enqueueTrigger(task: "ghost")
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        let history = await runs(rig, "adhoc")
        XCTAssertEqual(history.map(\.trigger), [.manual])
        let again = await rig.store.drainTriggers()
        XCTAssertTrue(again.isEmpty)
    }

    func testRunNowObeysForbid() async throws {
        let rig = rig(
            [TaskDefinition(name: "adhoc", run: "x", isolation: .none)], executor: FakeTaskExecutor(.init(holds: true)))
        try await rig.scheduler.runNow("adhoc")
        while rig.executor.requests.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        do {
            try await rig.scheduler.runNow("adhoc")
            XCTFail("a second run must be refused under forbid")
        } catch {
            XCTAssertEqual(error as? TaskError, .alreadyRunning("adhoc"))
        }
        do {
            try await rig.scheduler.runNow("nope")
            XCTFail("unknown task")
        } catch {
            XCTAssertEqual(error as? TaskError, .unknownTask("nope"))
        }
        rig.executor.release()
        await rig.scheduler.waitForRuns()
    }

    // MARK: - Alerts

    func testAFailingTaskAlertsAndASuccessClearsIt() async throws {
        let rig = rig([try hourly()], executor: FakeTaskExecutor(.init(exitCode: 1), .init(exitCode: 0)))
        await rig.scheduler.tick()
        rig.clock.set(TaskTestDates.utc("2026-06-10T13:00:01Z"))
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.alerts.withLock { $0.last }, ["task:t"])
        rig.clock.set(TaskTestDates.utc("2026-06-10T14:00:01Z"))
        await rig.scheduler.tick()
        await rig.scheduler.waitForRuns()
        XCTAssertEqual(rig.alerts.withLock { $0.last }, [])
    }

    func testNotifyFalseAndDisabledTasksRaiseNothing() async throws {
        let quiet = rig([try hourly(notify: false)], executor: FakeTaskExecutor(.init(exitCode: 1)))
        await quiet.scheduler.tick()
        quiet.clock.set(TaskTestDates.utc("2026-06-10T13:00:01Z"))
        await quiet.scheduler.tick()
        await quiet.scheduler.waitForRuns()
        XCTAssertEqual(quiet.alerts.withLock { $0.last }, [])
    }

    // MARK: - Lifecycle

    func testTheLoopRunsTicksAndStopsCleanly() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
        let ticks = Locked(0)
        let runner = TaskRunner(executor: FakeTaskExecutor(), store: store, secrets: FakeTaskSecrets())
        let scheduler = TaskScheduler(
            definitions: {
                ticks.withLock { $0 += 1 }; return []
            }, store: store, runner: runner, now: { clock.now },
            sleep: { _ in try await Task.sleep(for: .milliseconds(5)) })
        await scheduler.start()
        while ticks.withLock({ $0 }) < 3 { try await Task.sleep(for: .milliseconds(5)) }
        await scheduler.stop()
        let settled = ticks.withLock { $0 }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertLessThanOrEqual(ticks.withLock { $0 } - settled, 1)
    }

    func testStopCancelsRunningTasks() async throws {
        let rig = rig(
            [TaskDefinition(name: "adhoc", run: "x", isolation: .none)], executor: FakeTaskExecutor(.init(holds: true)))
        try await rig.scheduler.runNow("adhoc")
        while rig.executor.requests.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        await rig.scheduler.stop()
        let history = await runs(rig, "adhoc")
        XCTAssertEqual(history.first?.status, .cancelled)
    }

    func testABrokenConfigKeepsTheLastGoodTaskList() async throws {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory())
        let clock = TestClock(TaskTestDates.utc("2026-06-10T12:00:00Z"))
        let broken = Locked(false)
        let task = try hourly()
        let runner = TaskRunner(
            executor: FakeTaskExecutor(), store: store, secrets: FakeTaskSecrets(), now: { clock.now })
        let scheduler = TaskScheduler(
            definitions: {
                if broken.withLock({ $0 }) { throw ConfigError.invalid("tasks[0].run is required") }
                return [task]
            }, store: store, runner: runner, now: { clock.now })
        await scheduler.tick()
        broken.withLock { $0 = true }
        clock.set(TaskTestDates.utc("2026-06-10T13:00:01Z"))
        await scheduler.tick()
        await scheduler.waitForRuns()
        let history = await store.history(of: "t")
        XCTAssertEqual(history.count, 1)
    }
}
