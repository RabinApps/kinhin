import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The fleet cap of a fleet split between runtimes counts each runtime at its own slot shape, so small Docker slots
/// run beside the big Tart VMs and Apple containers instead of taking one of their slots.
final class PartitionedCapacityTests: XCTestCase {
    /// 18 cores and 64 GB, 2 CPU / 4 GB reserved: 16 CPU / 60 GB usable.
    private let host = HostResources(logicalCores: 18, memoryGB: 64, freeDiskGB: 900, arm64: true)

    private func config(borrow: Bool = false, docker: Bool = true, maxRunners: Int = 20) -> KinhinConfig {
        var cfg = makeTestConfig()
        cfg.maxRunners = maxRunners
        cfg.reserve = .init(cpu: 2, memoryGB: 4, diskGB: 10)
        cfg.vm.cpuCount = 5
        cfg.vm.memoryGB = 16
        cfg.container = .init(image: "ci", cpus: 4, memoryGB: 16)
        if docker { cfg.docker = .init(image: "ci", cpus: 1, memoryGB: 2, maxSlots: 3) }
        var budget = ["tart": 0.5, "appleContainer": 0.25]
        if docker { budget["docker"] = 0.15 }
        cfg.runtimes = .init(defaultRuntime: .tart, budget: budget, routes: [], borrowIdle: borrow)
        return cfg
    }

    func testTheFleetCapIsTheSumOfEachRuntimesOwnCount() {
        let cfg = config()
        let caps = RuntimeCapacity.caps(for: cfg, host: host)
        XCTAssertEqual(caps[.docker], 2, "15% of 16 CPU / 60 GB = 2 CPU / 9 GB: 2 slots of 1 CPU / 2 GB")
        let plan = Capacity.plan(for: cfg, host: host)
        XCTAssertEqual(plan.maxConcurrent, caps.values.reduce(0, +))
        XCTAssertGreaterThan(plan.maxConcurrent, caps[.docker] ?? 0)
    }

    func testDockerSlotsDoNotTakeABigSlot() {
        let withDocker = Capacity.plan(for: config(), host: host).maxConcurrent
        let without = Capacity.plan(for: config(docker: false), host: host).maxConcurrent
        XCTAssertEqual(withDocker - without, RuntimeCapacity.caps(for: config(), host: host)[.docker] ?? -1)
    }

    func testTheCapStaysWithinTheHostAfterReserve() {
        let cfg = config()
        var cpu = 0
        var memory = 0
        for (runtime, count) in RuntimeCapacity.caps(for: cfg, host: host) {
            let shape = RuntimeCapacity.shape(of: runtime, in: cfg)
            cpu += count * shape.cpu
            memory += count * shape.memoryGB
        }
        XCTAssertLessThanOrEqual(cpu, host.logicalCores - cfg.reserve.cpu)
        XCTAssertLessThanOrEqual(memory, host.memoryGB - cfg.reserve.memoryGB)
    }

    func testMaxRunnersStillBinds() {
        let plan = Capacity.plan(for: config(maxRunners: 2), host: host)
        XCTAssertEqual(plan.maxConcurrent, 2)
        XCTAssertTrue(plan.bindingConstraint.contains("max_runners"))
    }

    func testDockerStaysWithinMaxSlotsWhenBorrowing() {
        let plan = Capacity.plan(for: config(borrow: true), host: host)
        // Tart keeps its share, the remainder 10 CPU / 36 GB: 2. Apple container 3 (60 / 16, 16 / 4 = 4), Docker 3 (max_slots).
        XCTAssertEqual(plan.maxConcurrent, 2 + 3 + 3)
    }

    func testASinglePoolFleetKeepsThePrimaryRuntimesShape() {
        var cfg = config()
        cfg.runtimes = nil
        XCTAssertEqual(Capacity.plan(for: cfg, host: host).maxConcurrent, 3, "16 / 4 CPU = 4, 60 / 16 GB = 3")
    }
}
