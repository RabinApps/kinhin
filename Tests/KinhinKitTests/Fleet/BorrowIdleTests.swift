import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Several instances of one container image side by side, and `runtimes.borrow_idle`: containers using the share of
/// the host other runtimes leave idle.
final class BorrowIdleTests: XCTestCase {
    /// 16 CPU / 64 GB usable. Half and half, so each runtime's share holds two 4 CPU Tart VMs or four 2 CPU containers.
    private let host = HostResources(logicalCores: 16, memoryGB: 64, freeDiskGB: 900, arm64: true)

    private enum Linux { case unnamed, pool, docker }

    private func config(_ linux: Linux, borrow: Bool, extra: String = "") throws -> KinhinConfig {
        let section =
            switch linux {
            case .unnamed: "container: { image: ci, cpus: 2, memory_gb: 4 }"
            case .pool: "container:\n  image: ci\n  pools:\n    small: { cpus: 2, memory_gb: 4, labels: [small] }"
            case .docker: "docker: { image: ci, cpus: 2, memory_gb: 4 }"
            }
        let runtime = linux == .docker ? "docker" : "appleContainer"
        let yaml = """
            accounts:
              - name: github
                forge: github
                scope: "acme"
            labels: [self-hosted, arm64]
            max_runners: 20
            reserve: { cpu: 0, memory_gb: 0 }
            vm: { cpu: 4, memory_gb: 8 }
            runtimes:
              default: tart
              budget: { \(runtime): 0.5 }
              borrow_idle: \(borrow)
            \(section)
            \(extra)
            """
        return try ConfigLoader.parse(yaml, host: .macOS())
    }

    private func input(
        _ config: KinhinConfig, demand: [RuntimeID: Int], records: [VMRecord] = [], maxRunners: Int = 20
    ) -> ScalePlan.Input {
        let snapshot = Router.Snapshot.make(config: config, host: host)
        var input = ScalePlan.Input(
            records: records, demand: ["github": demand], attached: ["github"], maxRunners: maxRunners,
            capacityCap: 20, poolCaps: snapshot.caps, existingPools: Set(snapshot.model.pools.keys),
            defaultRuntime: .tart)
        input.borrow = snapshot.borrow
        if let container = config.container, !container.pools.isEmpty {
            input.containerPools = Dictionary(
                uniqueKeysWithValues: container.pools.map {
                    ($0.name, ScalePlan.ContainerPoolShape(cpus: $0.cpus, memoryGB: $0.memoryGB, max: $0.max))
                })
            input.defaultContainerPool = container.defaultPool.name
            input.containerPoolDemand = ["small": demand[.appleContainer] ?? 0]
            input.containerBudget = snapshot.containerBudget
        }
        return input
    }

    func testInstancesStartedAtALargerSizeStillTakeTheirOwnRoom() throws {
        let config = try config(.unnamed, borrow: true)
        let larger = running(1, .appleContainer).map { record in
            var record = record
            record.cpus = 10
            record.memoryGB = 40
            return record
        }
        let input = input(config, demand: [:], records: larger)

        let free = ScalePlan.freeRoom(for: .appleContainer, records: larger, input: input)

        XCTAssertEqual(free, .init(cpu: 6, memoryGB: 24))
    }

    private func starts(_ input: ScalePlan.Input, _ runtime: RuntimeID) -> Int {
        ScalePlan.make(input).slots.count { $0.runtime == runtime }
    }

    private func running(_ count: Int, _ runtime: RuntimeID) -> [VMRecord] {
        (0..<count).map { index in
            var record = VMRecord(id: "\(runtime.rawValue)-\(index)", phase: .busy)
            record.runtimeID = runtime
            return record
        }
    }

    private let images: [(Linux, RuntimeID)] = [
        (.unnamed, .appleContainer), (.pool, .appleContainer), (.docker, .docker),
    ]

    // MARK: - Several of one image

    func testSeveralInstancesOfOneImageStartInOnePass() throws {
        for (linux, runtime) in images {
            let input = input(try config(linux, borrow: false), demand: [runtime: 3])
            XCTAssertEqual(starts(input, runtime), 3, "\(linux)")
        }
    }

    func testGeneralNameJobsEachClaimTheirOwnInstance() throws {
        let config = try config(.pool, borrow: false, extra: "placement: { enabled: true }")
        let snapshot = Router.Snapshot.make(config: config, host: host)
        var room = PlacementRoom(input: input(config, demand: [:]))
        let job = ForgeJob(name: "build", runnerName: nil, repository: "acme/widgets", labels: ["kinhin"])
        let placed = Placement.resolve(
            Array(repeating: job, count: 4), targets: snapshot.placementTargets, sizes: [:]
        ) { target, _ in room.claim(.init(runtime: target.runtime, image: target.image, pool: target.pool)) }
        XCTAssertEqual(placed.jobs.map(\.runtimeHint), Array(repeating: .appleContainer, count: 4))
    }

    // MARK: - Borrowing

    func testOffTheShareStillBinds() throws {
        for (linux, runtime) in images {
            let off = input(try config(linux, borrow: false), demand: [runtime: 10])
            XCTAssertNil(off.borrow)
            XCTAssertEqual(starts(off, runtime), 4, "\(linux)")
        }
    }

    func testContainersBorrowTheIdleShare() throws {
        for (linux, runtime) in images {
            let input = input(try config(linux, borrow: true), demand: [runtime: 10])
            XCTAssertEqual(starts(input, runtime), 8, "\(linux): the whole host")
        }
    }

    func testAQueuedLenderKeepsItsRoom() throws {
        let input = input(try config(.pool, borrow: true), demand: [.appleContainer: 10, .tart: 1])
        XCTAssertEqual(starts(input, .tart), 1)
        XCTAssertEqual(starts(input, .appleContainer), 6, "one 4 CPU Tart VM is kept")
    }

    func testALenderNeverKeepsMoreThanItsShare() throws {
        let input = input(try config(.pool, borrow: true), demand: [.appleContainer: 10, .tart: 10])
        XCTAssertEqual(starts(input, .tart), 2)
        XCTAssertEqual(starts(input, .appleContainer), 4)
    }

    func testTartWaitsWhileTheHostIsBorrowed() throws {
        let input = input(
            try config(.pool, borrow: true), demand: [.tart: 1], records: running(8, .appleContainer))
        XCTAssertEqual(starts(input, .tart), 0)
    }

    func testAWarmVMIsNotBorrowed() throws {
        var warm = VMRecord(id: "warm", phase: .warm)
        warm.runtimeID = .tart
        var input = input(try config(.pool, borrow: true), demand: [.appleContainer: 10], records: [warm])
        input.warmPool = ["": 1]
        XCTAssertEqual(starts(input, .appleContainer), 6)
    }

    func testAnUnclaimedWarmVMGivesWayToASlotThatNeedsItsRoom() throws {
        var warm = VMRecord(id: "warm", phase: .warm)
        warm.runtimeID = .tart
        var input = input(
            try config(.pool, borrow: true), demand: [.tart: 1], records: running(6, .appleContainer) + [warm])
        input.warmPool = ["": 1]
        input.imageDemand = ["xcode": 1]
        let other = ScalePlan.make(input)
        XCTAssertEqual(other.slots.map(\.image), ["xcode"])
        XCTAssertEqual(other.evict, ["warm"])
        input.imageDemand = [:]
        let same = ScalePlan.make(input)
        XCTAssertEqual(same.claims, ["warm"])
        XCTAssertEqual(same.evict, [])
    }

    func testTheWarmPoolDoesNotKeepItsOwnRoomFromItself() throws {
        var input = input(try config(.pool, borrow: true), demand: [:], records: running(4, .appleContainer))
        input.warmPool = ["": 2]
        XCTAssertEqual(ScalePlan.make(input).warmSpawn, ["": 2])
        input.records = running(6, .appleContainer)
        XCTAssertEqual(ScalePlan.make(input).warmSpawn, ["": 1])
    }

    func testAQueuedNamedPoolKeepsItsOwnShape() {
        var input = ScalePlan.Input(
            records: [], demand: ["github": [.appleContainer: 1, .docker: 10]], attached: ["github"], maxRunners: 20,
            capacityCap: 20, poolCaps: [.appleContainer: 4, .docker: 4], existingPools: [.appleContainer, .docker],
            defaultRuntime: .docker)
        let small = RuntimeCapacity.Budget(cpu: 2, memoryGB: 4)
        input.borrow = .init(usable: .init(cpu: 16, memoryGB: 64), shapes: [.appleContainer: small, .docker: small])
        input.containerPools = [
            "small": .init(cpus: 2, memoryGB: 4, max: nil), "big": .init(cpus: 8, memoryGB: 16, max: nil),
        ]
        input.defaultContainerPool = "small"
        input.containerPoolDemand = ["big": 1]
        input.containerBudget = .init(cpu: 8, memoryGB: 32)
        XCTAssertEqual(starts(input, .docker), 4)
        XCTAssertEqual(starts(input, .appleContainer), 1)
    }

    func testTheOtherLimitsStillBind() throws {
        let capped = input(try config(.pool, borrow: true), demand: [.appleContainer: 10], maxRunners: 5)
        XCTAssertEqual(starts(capped, .appleContainer), 5)
        var pooled = input(try config(.pool, borrow: true), demand: [.appleContainer: 10])
        pooled.containerPools["small"]?.max = 3
        XCTAssertEqual(starts(pooled, .appleContainer), 3)
        var slots = input(try config(.docker, borrow: true), demand: [.docker: 10])
        slots.borrow?.dockerMaxSlots = 6
        XCTAssertEqual(starts(slots, .docker), 6)
    }

    // MARK: - Config

    func testTheRuntimesEditorKeepsBorrowIdle() throws {
        let rc = KinhinConfig.RuntimeConfig(budget: ["docker": 0.5], borrowIdle: true)
        let parsed = try RuntimesConfigEditor.parsed(from: RuntimesConfigEditor.sectionText(rc))
        XCTAssertEqual(parsed?.borrowIdle, true)
    }
}
