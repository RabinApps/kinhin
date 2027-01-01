import XCTest

@testable import KinhinKit

/// Planning jobs that ask for their own size: one instance each, in room counted by CPU and memory, first in, first out
/// with the ordinary jobs.
final class ScalePlanSizedTests: XCTestCase {
    private func date(_ age: Double) -> Date { Date(timeIntervalSince1970: 1_000 + age) }

    private func job(
        _ cpus: Int, _ memoryGB: Int, at age: Double? = 0, runtime: RuntimeID = .tart, account: String = "a",
        pin: Int? = nil, pool: String? = nil
    ) -> ScalePlan.SizedJob {
        .init(
            account: account, runtime: runtime, pool: pool, request: .init(cpus: cpus, memoryGB: memoryGB),
            size: .init(cpu: cpus, memoryGB: memoryGB), enqueuedAt: age.map(date), pin: pin)
    }

    private func record(
        _ id: String, _ phase: VMPhase, sized: ScalePlan.SizedJob? = nil, runtime: RuntimeID = .tart, age: Double = 0
    ) -> VMRecord {
        var record = VMRecord(id: id, phase: phase, createdAt: date(age))
        record.platform = "a"
        record.runtimeID = runtime
        record.cpus = 4
        record.memoryGB = 8
        record.take(sized?.slot.size)
        return record
    }

    /// A Tart fleet of 4 CPU, 8 GB VMs on 16 CPUs and 32 GB: room for four.
    private func input(
        _ records: [VMRecord] = [], sized: [ScalePlan.SizedJob] = [], ordinary: [Double] = [], max: Int = 10,
        minRunners: Int = 0
    ) -> ScalePlan.Input {
        var input = ScalePlan.Input(
            records: records, demand: ordinary.isEmpty ? [:] : ["a": [.tart: ordinary.count]], attached: ["a"],
            queueDatesByAccount: ["a": [.tart: ordinary.map(date)]], minRunners: minRunners, maxRunners: max,
            capacityCap: min(max, 4), existingPools: [.tart], defaultRuntime: .tart)
        input.shapes = [.tart: .init(cpu: 4, memoryGB: 8)]
        input.jobBudgets = [.tart: .init(cpu: 16, memoryGB: 32)]
        input.jobShares = input.jobBudgets
        input.sizedJobs = sized
        return input
    }

    private func sizes(_ plan: ScalePlan) -> [Int?] { plan.slots.map(\.size?.cpus) }

    func testEachSizedJobGetsAnInstanceOfItsSize() {
        let plan = ScalePlan.make(input(sized: [job(8, 16), job(2, 4)]))
        XCTAssertEqual(plan.slots.map(\.size), [job(8, 16).slot.size, job(2, 4).slot.size])
        XCTAssertEqual(plan.desired, 2)
        XCTAssertEqual(plan.target, 2)
        XCTAssertEqual(plan.unmetByPool, [.tart: 2])
    }

    func testWithoutSizedJobsThePlanIsTheOrdinaryOne() {
        let input = input([record("x", .ready)], ordinary: [0, 1, 2])
        XCTAssertEqual(ScalePlan.make(input), ScalePlan.ordinary(input))
    }

    func testAStartedInstanceCoversItsJobAndNoOther() {
        let sized = job(8, 16)
        for phase in [VMPhase.cloning, .registering, .ready] {
            XCTAssertEqual(ScalePlan.make(input([record("s", phase, sized: sized)], sized: [sized])).slots, [])
        }
        let other = ScalePlan.make(input([record("s", .ready, sized: sized)], sized: [job(6, 16)]))
        XCTAssertEqual(sizes(other), [6])
        XCTAssertEqual(other.scaleDown, ["s"])
        let otherAccount = ScalePlan.make(input([record("s", .ready, sized: sized)], sized: [job(8, 16, account: "b")]))
        XCTAssertEqual(otherAccount.slots.map(\.account), ["b"])
    }

    func testAnInstanceWhoseRunnerTookAnotherJobIsReplaced() {
        let sized = job(4, 8)
        XCTAssertEqual(sizes(ScalePlan.make(input([record("s", .busy, sized: sized)], sized: [sized]))), [4])
    }

    func testAnOrdinaryJobIsNotCoveredByASizedInstance() {
        let plan = ScalePlan.make(input([record("s", .ready, sized: job(4, 8))], sized: [job(4, 8)], ordinary: [0]))
        XCTAssertEqual(sizes(plan), [nil])
        XCTAssertEqual(plan.scaleDown, [])
    }

    func testRoomIsCountedByCPUAndMemory() {
        XCTAssertEqual(sizes(ScalePlan.make(input([record("s", .busy, sized: job(12, 8))], sized: [job(6, 8)]))), [])
        XCTAssertEqual(sizes(ScalePlan.make(input([record("s", .busy, sized: job(4, 28))], sized: [job(4, 8)]))), [])
        XCTAssertEqual(sizes(ScalePlan.make(input([record("s", .busy, sized: job(12, 8))], sized: [job(4, 24)]))), [4])
    }

    func testSmallJobsPackPastTheConfiguredCount() {
        let plan = ScalePlan.make(input(sized: (0..<8).map { job(2, 4, at: Double($0)) }))
        XCTAssertEqual(plan.slots.count, 8, "8 of 2 CPUs fill what 4 configured VMs would")
        XCTAssertEqual(ScalePlan.make(input(sized: (0..<8).map { _ in job(2, 4) }, max: 3)).slots.count, 3)
    }

    func testTheOrdinaryPlanSeesTheRoomALargeJobTakes() {
        let plan = ScalePlan.make(input(sized: [job(12, 8)], ordinary: [1, 2, 3]))
        XCTAssertEqual(sizes(plan), [12, nil])
    }

    // MARK: - Order

    func testAnOlderJobThatDoesNotFitKeepsItsRoom() {
        let busy = (0..<3).map { record("b\($0)", .busy) }
        let blocked = ScalePlan.make(input(busy, sized: [job(8, 16, at: 0)], ordinary: [1, 2]))
        XCTAssertEqual(blocked.slots, [], "4 CPUs are free, and kept for the older job")
        let younger = ScalePlan.make(input(busy, sized: [job(8, 16, at: 5)], ordinary: [1, 2]))
        XCTAssertEqual(sizes(younger), [nil], "the ordinary jobs were first")
    }

    func testAYoungerJobTakesWhatTheOrdinaryOnesLeave() {
        XCTAssertEqual(sizes(ScalePlan.make(input(sized: [job(8, 16, at: 5)], ordinary: [1, 2]))), [nil, nil, 8])
        XCTAssertEqual(sizes(ScalePlan.make(input(sized: [job(8, 16, at: 5)], ordinary: [1, 2, 3]))), [nil, nil, nil])
    }

    func testCoveredOrdinaryJobsAreNotAhead() {
        let plan = ScalePlan.make(input([record("r", .ready)], sized: [job(12, 24, at: 2)], ordinary: [1, 3]))
        XCTAssertEqual(sizes(plan), [12], "the job of 1 has a runner, that of 3 is younger")
    }

    func testAPinnedOrUndatedJobGoesFirst() {
        XCTAssertEqual(sizes(ScalePlan.make(input(sized: [job(16, 32, at: 9, pin: 0)], ordinary: [1]))), [16])
        XCTAssertEqual(sizes(ScalePlan.make(input(sized: [job(16, 32, at: nil)], ordinary: [1]))), [16])
        let two = ScalePlan.make(input(sized: [job(10, 8, at: 1), job(12, 8, at: 2, pin: 0)]))
        XCTAssertEqual(sizes(two), [12])
    }

    func testASmallerJobMayPassOnlyWhereItDelaysNobody() {
        let busy = record("b", .busy, sized: job(8, 8))
        XCTAssertEqual(sizes(ScalePlan.make(input([busy], sized: [job(12, 8, at: 0), job(4, 8, at: 1)]))), [])
    }

    // MARK: - Making room

    func testAnIdleFloorRunnerGivesWay() {
        let floor = [record("old", .ready, age: 0), record("busy", .busy, age: 1)]
        let plan = ScalePlan.make(input(floor, sized: [job(12, 24)], minRunners: 2))
        XCTAssertEqual(plan.scaleDown, ["old"])
        XCTAssertEqual(plan.slots, [], "it starts once the room is free, and the floor does not take it back")
        let whole = ScalePlan.make(input(floor, sized: [job(16, 24)], minRunners: 2))
        XCTAssertEqual(whole.scaleDown, [], "not while a busy one still stands in the way")
    }

    func testAnUnreadableQueueDeletesNothing() {
        var held = input([record("s", .ready, sized: job(4, 8)), record("r", .ready)], sized: [job(16, 32)])
        held.failedForges = ["b"]
        let plan = ScalePlan.make(held)
        XCTAssertEqual(plan.scaleDown, [])
        XCTAssertTrue(plan.scaleDownHeld)
    }

    func testWarmVMsAreEvictedForALargeJob() {
        var warm = record("w", .warm)
        warm.pooled = true
        warm.platform = nil
        var fleet = input([warm], sized: [job(14, 16)])
        fleet.warmPool = ["": 1]
        fleet.now = date(1)
        let plan = ScalePlan.make(fleet)
        XCTAssertEqual(sizes(plan), [14])
        XCTAssertEqual(plan.evict, ["w"])
        XCTAssertEqual(plan.claims, [], "a warm VM has the configured size")
        XCTAssertEqual(plan.warmSpawn, [:])
    }

    // MARK: - Limits

    func testAHeldRuntimeStartsAndReservesNothing() {
        var held = input(sized: [job(4, 8)])
        held.heldRuntimes = [.tart]
        XCTAssertEqual(ScalePlan.make(held).slots, [])
        held.existingPools = []
        XCTAssertEqual(ScalePlan.make(held).slots, [])
    }

    func testDockerSlotsAndPoolLimitsHold() {
        var docker = input(sized: [job(1, 1, runtime: .docker), job(1, 1, runtime: .docker)])
        docker.existingPools = [.docker]
        docker.jobBudgets = [.docker: .init(cpu: 8, memoryGB: 8)]
        docker.dockerMaxSlots = 1
        XCTAssertEqual(ScalePlan.make(docker).slots.count, 1)

        var pools = input(
            sized: [job(1, 2, runtime: .appleContainer, pool: "p"), job(1, 2, runtime: .appleContainer, pool: "p")])
        pools.existingPools = [.appleContainer]
        pools.jobBudgets = [.appleContainer: .init(cpu: 8, memoryGB: 8)]
        pools.containerPools = ["p": .init(cpus: 2, memoryGB: 4, max: 1)]
        pools.defaultContainerPool = "p"
        XCTAssertEqual(ScalePlan.make(pools).slots.map(\.pool), ["p"])
        pools.unavailableContainerPools = ["p"]
        XCTAssertEqual(ScalePlan.make(pools).slots, [])
        pools.unavailableContainerPools = []
        var running = VMRecord(id: "r", phase: .busy)
        running.runtimeID = .appleContainer
        running.pool = "p"
        pools.containerPools["p"]?.max = nil
        pools.records = [running]
        pools.sizedJobs = [job(7, 2, runtime: .appleContainer, pool: "p")]
        XCTAssertEqual(ScalePlan.make(pools).slots, [], "a record without a size counts at its pool's")
    }

    /// A container may take the room Tart leaves idle, but a job larger than its own share holds nothing back.
    func testBorrowedRoom() {
        func plan(_ size: Int, tartBusy: Int) -> ScalePlan {
            var input = input(
                (0..<tartBusy).map { record("t\($0)", .busy) }, sized: [job(size, 8, runtime: .docker)],
                ordinary: [5])
            input.existingPools = [.tart, .docker]
            input.poolCaps = [.tart: 2, .docker: 4]
            input.jobBudgets = [.docker: .init(cpu: 16, memoryGB: 32), .tart: .init(cpu: 8, memoryGB: 16)]
            input.jobShares = [.docker: .init(cpu: 8, memoryGB: 16), .tart: .init(cpu: 8, memoryGB: 16)]
            input.shapes[.docker] = .init(cpu: 2, memoryGB: 4)
            input.borrow = .init(usable: .init(cpu: 16, memoryGB: 32), shapes: input.shapes)
            return ScalePlan.make(input)
        }
        XCTAssertEqual(sizes(plan(12, tartBusy: 0)), [12, nil], "4 CPUs are kept for the Tart job")
        XCTAssertEqual(sizes(plan(14, tartBusy: 0)), [nil], "it waits, and holds nothing back")
    }

    // MARK: - Reclaim

    func testAnIdleReclaimTakesASizedInstanceAndCountsItForNoFloor() {
        let idle = input([record("s", .ready, sized: job(4, 8)), record("r", .ready)], minRunners: 1)
        XCTAssertEqual(ScalePlan.idleReclaimable(idle), ["s"])
    }

    func testPlacementGivesAnOrdinaryJobNoSizedInstance() {
        var room = PlacementRoom(input: input([record("s", .ready, sized: job(12, 8))], max: 4))
        XCTAssertTrue(room.claim(.init(runtime: .tart, image: nil, pool: nil), size: .init(cpus: 4, memoryGB: 8)))
        XCTAssertFalse(room.claim(.init(runtime: .tart, image: nil, pool: nil)))
    }

    func testPlacementFindsTheInstanceOfASizedJobOnce() {
        var started = record("s", .ready, sized: job(12, 8))
        started.platform = "a"
        var room = PlacementRoom(input: input([started], max: 4))
        let (key, size) = (PlacementRoom.Key(runtime: .tart, image: nil, pool: nil), job(12, 8).request)
        XCTAssertFalse(room.claimStarted(key, size: .init(cpus: 1), account: "a"))
        XCTAssertFalse(room.claimStarted(key, size: size, account: "b"))
        XCTAssertTrue(room.claimStarted(key, size: size, account: "a"))
        XCTAssertFalse(room.claimStarted(key, size: size, account: "a"))
    }
}
