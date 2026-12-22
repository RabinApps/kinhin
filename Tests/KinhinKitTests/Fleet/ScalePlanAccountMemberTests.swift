import XCTest

@testable import KinhinKit

/// Several accounts with named container pools or Tart images (#159): a new instance registers on an account that has
/// jobs for its pool or image, and one account's idle instance does not cover another account's job.
final class ScalePlanAccountMemberTests: XCTestCase {
    private let epoch = Date(timeIntervalSince1970: 1_000_000)

    private func record(
        _ id: String, _ account: String, pool: String, phase: VMPhase = .ready,
        runtime: RuntimeID = .appleContainer
    ) -> VMRecord {
        var record = VMRecord(id: id, phase: phase, createdAt: epoch)
        record.platform = account
        record.runtimeID = runtime
        if runtime == .tart { record.image = pool } else { record.pool = pool }
        return record
    }

    /// `jobs`: account → pool (or Tart image) → queued jobs. `order`: the accounts, oldest job first.
    private func input(
        _ jobs: [String: [String: Int]], order: [String] = ["alpha", "beta"], records: [VMRecord] = [],
        minIdle: [ScalePlan.IdleKey: Int] = [:], appMax: Int? = nil, runtime: RuntimeID = .appleContainer
    ) -> ScalePlan.Input {
        let totals = jobs.mapValues { $0.values.reduce(0, +) }.filter { $0.value > 0 }
        var input = ScalePlan.Input(
            records: records, demand: totals.mapValues { [runtime: $0] }, attached: ["alpha", "beta"],
            maxRunners: 7, capacityCap: 7, existingPools: [runtime], defaultRuntime: runtime)
        var byMember: [String: Int] = [:]
        for pools in jobs.values { byMember.merge(pools, uniquingKeysWith: +) }
        var dates: [String: [ScalePlan.IdleKey: [Date]]] = [:]
        for (account, pools) in jobs {
            let age = TimeInterval(order.firstIndex(of: account) ?? order.count)
            input.queueDatesByAccount[account] = [
                runtime: Array(repeating: epoch.addingTimeInterval(age), count: totals[account] ?? 0)
            ]
            for (member, count) in pools {
                let key =
                    runtime == .tart
                    ? ScalePlan.IdleKey(runtime: runtime, image: member)
                    : ScalePlan.IdleKey(runtime: runtime, pool: member)
                dates[account, default: [:]][key] = Array(repeating: epoch.addingTimeInterval(age), count: count)
            }
        }
        input.perAccount.dates = dates
        if runtime == .tart {
            input.imageDemand = byMember
            input.perAccount.images = jobs
        } else {
            input.containerPoolDemand = byMember
            input.perAccount.containerPools = jobs
            input.containerPools = [
                "native": .init(cpus: 2, memoryGB: 4), "app": .init(cpus: 2, memoryGB: 4, max: appMax),
            ]
            input.defaultContainerPool = "native"
        }
        input.minIdle = minIdle
        input.now = epoch.addingTimeInterval(60)
        return input
    }

    private func placed(_ plan: ScalePlan) -> [String] {
        plan.slots.map { "\($0.account)/\($0.pool ?? $0.image ?? "-")\($0.idle ? " idle" : "")" }.sorted()
    }

    /// The pass after `plan`, with its slots now starting.
    private func nextPass(_ plan: ScalePlan, from input: ScalePlan.Input) -> ScalePlan {
        var next = input
        next.records += plan.slots.enumerated().map { ScalePlan.simulated($1, id: "new-\($0)") }
        return ScalePlan.make(next)
    }

    private let oneEach = ["alpha": ["app": 1], "beta": ["native": 1]]

    func testASingleAccountsJobStartsInItsPool() {
        XCTAssertEqual(placed(ScalePlan.make(input(["alpha": ["app": 1]]))), ["alpha/app"])
    }

    func testEachRunnerRegistersOnTheAccountQueuedForItsPoolWhicheverJobIsOlder() {
        for order in [["alpha", "beta"], ["beta", "alpha"]] {
            let plan = ScalePlan.make(input(oneEach, order: order))
            XCTAssertEqual(placed(plan), ["alpha/app", "beta/native"], "\(order)")
        }
    }

    func testAPoolsMaxDoesNotPushItsAccountIntoAnotherPool() {
        let plan = ScalePlan.make(input(["alpha": ["app": 3], "beta": ["native": 1]], appMax: 2))
        XCTAssertEqual(placed(plan), ["alpha/app", "alpha/app", "beta/native"])
    }

    func testAWaitingJobBehindAFullPoolDoesNotTakeAnotherPoolsRunner() {
        let busy = [
            record("a1", "alpha", pool: "app", phase: .busy), record("a2", "alpha", pool: "app", phase: .busy),
        ]
        let plan = ScalePlan.make(input(["alpha": ["app": 1], "beta": ["native": 1]], records: busy, appMax: 2))
        XCTAssertEqual(placed(plan), ["beta/native"])
    }

    /// Alpha has three busy instances and beta one ready instance, and nothing is queued for `app`. The top-up goes
    /// to the account with fewer instances, so beta: a busy instance still counts toward its account's total.
    func testAnIdleTopUpCountsBusyInstancesInAnAccountsTotal() {
        let records = [
            record("a1", "alpha", pool: "native", phase: .busy), record("a2", "alpha", pool: "native", phase: .busy),
            record("a3", "alpha", pool: "native", phase: .busy), record("b1", "beta", pool: "native"),
        ]
        let floor = [ScalePlan.IdleKey(runtime: .appleContainer, pool: "app"): 1]
        let plan = ScalePlan.make(input([:], records: records, minIdle: floor))
        XCTAssertEqual(placed(plan), ["beta/app idle"])
    }

    func testAFreedPoolGoesToTheAccountWaitingForIt() {
        let records = [
            record("a1", "alpha", pool: "app", phase: .busy), record("i", "alpha", pool: "native"),
        ]
        let plan = ScalePlan.make(input(["alpha": ["app": 1], "beta": ["native": 1]], records: records, appMax: 2))
        XCTAssertEqual(Set(placed(plan)), ["alpha/app", "beta/native"])
    }

    func testCrossRegisteredIdleRunnersAreReplacedAndRemoved() {
        let records = [record("b", "beta", pool: "app"), record("a", "alpha", pool: "native")]
        let first = input(oneEach, records: records)
        let plan = ScalePlan.make(first)
        XCTAssertEqual(placed(plan), ["alpha/app", "beta/native"])
        XCTAssertEqual(Set(nextPass(plan, from: first).scaleDown), ["a", "b"])
    }

    func testAnIdleTopUpIsNotSteeredByAnotherPoolsDemand() {
        let floor = [ScalePlan.IdleKey(runtime: .appleContainer, pool: "app"): 1]
        let plan = ScalePlan.make(input(["beta": ["native": 1]], minIdle: floor))
        XCTAssertEqual(placed(plan), ["alpha/app idle", "beta/native"])
    }

    func testTartImagesRegisterOnTheAccountQueuedForThem() {
        let jobs = ["alpha": ["app": 1], "beta": ["": 1]]
        for order in [["alpha", "beta"], ["beta", "alpha"]] {
            let plan = ScalePlan.make(input(jobs, order: order, runtime: .tart))
            XCTAssertEqual(
                plan.slots.map { "\($0.account)/\($0.image ?? "")" }.sorted(), ["alpha/app", "beta/"], "\(order)")
        }
    }

    func testCrossRegisteredTartRunnersAreReplaced() {
        let records = [
            record("b", "beta", pool: "app", runtime: .tart), record("a", "alpha", pool: "", runtime: .tart),
        ]
        let first = input(["alpha": ["app": 1], "beta": ["": 1]], records: records, runtime: .tart)
        let plan = ScalePlan.make(first)
        XCTAssertEqual(plan.slots.map { "\($0.account)/\($0.image ?? "")" }.sorted(), ["alpha/app", "beta/"])
        XCTAssertEqual(Set(nextPass(plan, from: first).scaleDown), ["a", "b"])
    }

    func testATartTopUpIsNotSteeredByAnotherImagesDemand() {
        let floor = [ScalePlan.IdleKey(runtime: .tart, image: "app"): 1]
        let plan = ScalePlan.make(input(["beta": ["": 1]], minIdle: floor, runtime: .tart))
        XCTAssertEqual(
            plan.slots.map { "\($0.account)/\($0.image ?? "")\($0.idle ? " idle" : "")" }.sorted(),
            ["alpha/app idle", "beta/"])
    }

    func testQueueSnapshotKeepsDatesPerPoolWithTakenJobsFirst() {
        func job(_ name: String, at seconds: TimeInterval, assigned: Bool = false) -> ForgeJob {
            ForgeJob(
                name: name, runnerName: nil, repository: nil,
                correlation: JobCorrelation(enqueuedAt: epoch.addingTimeInterval(seconds)), isAssigned: assigned)
        }
        let key = ScalePlan.IdleKey(runtime: .appleContainer, pool: "app")
        let snapshot = FleetEngine.queueSnapshot(
            [("alpha", [job("waiting", at: 1), job("taken", at: 5, assigned: true)])],
            runtime: { _ in .appleContainer }, member: { _, _ in key })
        XCTAssertEqual(
            snapshot.datesByMember["alpha"]?[key], [epoch.addingTimeInterval(5), epoch.addingTimeInterval(1)])
    }
}
