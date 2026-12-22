import XCTest

@testable import KinhinKit

/// A retiring instance (its job is done, its replacement is not online yet) takes room but counts as no runner.
final class ScalePlanRetiringTests: XCTestCase {
    private func record(_ id: String, _ phase: VMPhase, retiring: Bool = false, age: TimeInterval = 0) -> VMRecord {
        var record = VMRecord(id: id, phase: phase, createdAt: Date(timeIntervalSince1970: 1_000 + age))
        record.platform = "bb"
        record.runtimeID = .tart
        if retiring { record.retiring = true }
        return record
    }

    private func plan(
        _ records: [VMRecord], minRunners: Int = 0, minIdle: Int = 0, max: Int = 4, tartCap: Int? = nil
    ) -> ScalePlan {
        var input = ScalePlan.Input(
            records: records, demand: [:], attached: ["bb"], minRunners: minRunners, maxRunners: max, capacityCap: max,
            existingPools: [.tart], defaultRuntime: .tart)
        if let tartCap { input.poolCaps = [.tart: tartCap] }
        input.minIdle = [.init(runtime: .tart): minIdle]
        return ScalePlan.make(input)
    }

    func testItsReplacementStartsBesideIt() {
        let old = record("old", .ready, retiring: true)
        XCTAssertEqual(plan([record("old", .ready)], minRunners: 1).slots.count, 0)
        XCTAssertEqual(plan([old], minRunners: 1).slots.count, 1)
        XCTAssertEqual(plan([old], minIdle: 1).slots.count, 1)
        XCTAssertEqual(plan([old]).slots.count, 0, "no floor, no replacement")
    }

    func testOneReplacementIsEnoughAndNeitherIsSurplus() {
        for phase in [VMPhase.cloning, .ready] {
            let both = plan(
                [record("old", .ready, retiring: true), record("new", phase, age: 1)], minRunners: 1)
            XCTAssertEqual(both.slots.count, 0)
            XCTAssertEqual(both.scaleDown, [], "the old runner's own watch deletes it")
        }
    }

    /// Apple allows two macOS VMs: a replacement never starts a third, nor goes past `max_runners`.
    func testItNeedsRoom() {
        let full = [record("old", .ready, retiring: true), record("b", .busy, age: 1)]
        XCTAssertEqual(plan(full, minRunners: 2, tartCap: 2).slots.count, 0)
        XCTAssertEqual(plan(full, minRunners: 2, max: 2).slots.count, 0)
        XCTAssertEqual(plan(full, minRunners: 2, tartCap: 3).slots.count, 1)
    }

    func testASurplusRunnerStillGoes() {
        let records = [
            record("old", .ready, retiring: true), record("a", .ready, age: 1), record("b", .ready, age: 2),
        ]
        XCTAssertEqual(plan(records, minRunners: 1).scaleDown, ["a"])
    }
}
