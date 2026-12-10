import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The fleet and tasks share one limit through the instance ledger. A second `InstanceLedger` on the same directory
/// stands in for another process: `flock` conflicts between open files, not between processes only.
final class SharedSlotsEngineTests: XCTestCase {
    private let directory = TaskTestDates.temporaryDirectory()
    private let tart = FakeTart()
    private let github = FakeGitHub()
    private lazy var engineLedger = InstanceLedger(directory: directory)
    private lazy var tasks = TaskInstanceSlots(ledger: InstanceLedger(directory: directory))

    private func makeEngine(maxRunners: Int = 4, warmPool: Int = 0, macOS: Bool = true) -> FleetEngine {
        var config = makeTestConfig()
        config.maxRunners = maxRunners
        // Small enough that the test host fits `max_runners` of them.
        config.vm.cpuCount = 2
        config.vm.memoryGB = 4
        config.warmPool = warmPool
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, spawnStagger: .zero, exitWatchInterval: .milliseconds(20))
        dependencies.instanceLedger = engineLedger
        dependencies.isMacOSGuest = { _ in macOS }
        return FleetEngine(
            config: config, github: github, tart: tart, store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            dependencies: dependencies)
    }

    private func runTask(_ name: String, macOS: Bool = true) async throws {
        try await Self.acquire(name, tasks: tasks, tart: tart, macOS: macOS, timeout: 0)
    }

    /// A task still waiting for its slot, as one in another process would be.
    private func waitingTask() async throws -> Task<Void, Error> {
        let (tasks, tart) = (self.tasks, self.tart)
        let waiting = Task { @Sendable in
            try await Self.acquire("t", tasks: tasks, tart: tart, macOS: true, timeout: 20)
        }
        try await waitUntil { ((try? tasks.ledger.firstWaitingTask(listed: [])) ?? nil) != nil }
        return waiting
    }

    private static func acquire(
        _ name: String, tasks: TaskInstanceSlots, tart: FakeTart, macOS: Bool, timeout: TimeInterval
    ) async throws {
        try await tasks.acquire(
            "kinhintask-\(name)", runtime: .tart, limits: .init(total: 4, isMacOS: macOS), timeout: timeout,
            pollInterval: .milliseconds(5),
            running: {
                try await tart.list().filter { $0.status == "running" }
                    .map { TaskSlotOccupant(name: $0.name, isMacOS: macOS) }
            })
    }

    private func assertNoSlot(_ name: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        do {
            try await runTask(name)
            XCTFail("expected no slot", file: file, line: line)
        } catch is TaskSlotError {}
    }

    func testTasksHoldingBothMacOSSlotsKeepTheFleetFromStartingAVM() async throws {
        try await runTask("a")
        try await runTask("b")
        github.queueDepth = 1
        let engine = makeEngine()
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.count, 0)
        XCTAssertTrue(tart.cloneCalls.isEmpty)
        // The fleet's place in line is ahead of a task that comes now.
        tasks.release("kinhintask-a")
        try await assertNoSlot("later")
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.count, 1)
    }

    func testTheFleetsInstancesCountForTasks() async throws {
        github.queueDepth = 2
        let engine = makeEngine()
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.count, 2)
        // Before any VM is up: the records alone hold the slots.
        try await assertNoSlot("third")
        for record in engine.store.all { await engine.deleteVMRecord(id: record.id, reason: "test") }
        try await runTask("third")
    }

    func testTasksCountAgainstTheFleetsCapacity() async throws {
        try await runTask("a", macOS: false)
        github.queueDepth = 3
        let engine = makeEngine(maxRunners: 2, macOS: false)
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.count, 1)
    }

    func testLinuxGuestsAreNotHeldToTheMacOSLimit() async throws {
        github.queueDepth = 3
        let engine = makeEngine(macOS: false)
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.count, 3)
    }

    func testRunningVMsThatAreNotKinhinsCountTowardTheMacOSLimit() async throws {
        for name in ["mine-1", "mine-2"] { tart.seed(TartVM(name: name, source: "", status: "running")) }
        github.queueDepth = 1
        let engine = makeEngine()
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.count, 0)
    }

    func testAWaitingTaskGetsAWarmInstancesSlot() async throws {
        let engine = makeEngine(warmPool: 2)
        try await engine.reconcileOnce()
        try await waitUntil { engine.store.all.count == 2 && engine.store.all.allSatisfy { $0.phase == .warm } }
        let waiting = try await waitingTask()
        try await engine.reconcileOnce()
        try await waiting.value
        XCTAssertEqual(engine.store.all.count, 1)
        // The pool is not topped up into the task's slot.
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.store.all.count, 1)
    }

    func testAnIdleRunnerMakesRoomForAWaitingTaskButABusyOneDoesNot() async throws {
        github.queueDepth = 2
        let engine = makeEngine()
        try await engine.reconcileOnce()
        try await waitUntil { engine.store.all.count == 2 && engine.store.all.allSatisfy { $0.phase == .ready } }
        github.queueDepth = 0
        let ids = engine.store.all.map(\.id)
        for id in ids { github.register(name: id, busy: true) }
        let waiting = try await waitingTask()
        await engine.yieldToWaitingTask()
        await engine.settleDeletes()
        XCTAssertEqual(engine.store.all.count, 2, "busy runners are left to finish")
        waiting.cancel()
        _ = await waiting.result
    }

    func testAnIdleRunnerIsDeletedForAWaitingTask() async throws {
        github.queueDepth = 2
        let engine = makeEngine()
        try await engine.reconcileOnce()
        try await waitUntil { engine.store.all.count == 2 && engine.store.all.allSatisfy { $0.phase == .ready } }
        github.queueDepth = 0
        for id in engine.store.all.map(\.id) { github.register(name: id) }
        let waiting = try await waitingTask()
        await engine.yieldToWaitingTask()
        await engine.settleDeletes()
        try await waiting.value
        XCTAssertEqual(engine.store.all.count, 1, "one runner, not both")
    }
}
