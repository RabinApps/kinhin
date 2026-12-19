import XCTest

@testable import KinhinKit

/// A plan whose runtimes and images differ in how many jobs an instance takes (`runners_per_vm` above 1 under `strict`).
final class ScalePlanDensityTests: XCTestCase {
    private func input(
        _ demand: [RuntimeID: Int], images: [String: Int] = [:], strict: Bool = true, records: [VMRecord] = []
    ) -> ScalePlan.Input {
        var input = ScalePlan.Input(
            records: records, demand: ["gh": demand], attached: ["gh"], runnersPerVM: 2, maxRunners: 10,
            capacityCap: 10, existingPools: [.tart, .appleContainer], defaultRuntime: .tart, imageDemand: images)
        input.perAccount.images = images.isEmpty ? [:] : ["gh": images]
        if strict {
            input.singleRunner = SingleRunnerTargets(
                runtimes: [.appleContainer, .docker, .host], macOSImages: ["", "mac"])
        }
        return input
    }

    private func count(_ plan: ScalePlan, _ runtime: RuntimeID, image: String? = nil) -> Int {
        plan.slots.count { $0.runtime == runtime && (image == nil || $0.image == image) }
    }

    func testContainersGetOneInstancePerJobWhileMacOSVMsTakeTwo() {
        let plan = ScalePlan.make(input([.tart: 4, .appleContainer: 3]))
        XCTAssertEqual(count(plan, .tart), 2)
        XCTAssertEqual(count(plan, .appleContainer), 3)
        XCTAssertEqual(plan.desired, 5)
    }

    func testALinuxImageGetsOneVMPerJob() {
        let plan = ScalePlan.make(input([.tart: 4], images: ["linux": 2]))
        XCTAssertEqual(count(plan, .tart, image: "linux"), 2)
        XCTAssertEqual(count(plan, .tart), 3, "two Linux VMs and one shared macOS VM")
    }

    func testIdleContainersWithAJobEachAreNotScaledDown() {
        let records = ["a", "b"].map { id -> VMRecord in
            var record = VMRecord(id: id, phase: .ready)
            record.runtimeID = .appleContainer
            record.platform = "gh"
            return record
        }
        let plan = ScalePlan.make(input([.appleContainer: 2], records: records))
        XCTAssertEqual(plan.scaleDown, [])
        XCTAssertEqual(plan.slots.count, 0)
    }

    func testOutsideStrictOneFigureCoversEveryRuntime() {
        let plan = ScalePlan.make(input([.tart: 4, .appleContainer: 4], strict: false))
        XCTAssertEqual(count(plan, .tart), 2)
        XCTAssertEqual(count(plan, .appleContainer), 2)
        XCTAssertEqual(plan.desired, 4)
    }
}
