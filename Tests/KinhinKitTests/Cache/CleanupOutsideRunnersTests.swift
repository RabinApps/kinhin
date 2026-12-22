import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `kinhin cleanup` and `kinhin reset` and the runners that stay on this Mac.
final class CleanupOutsideRunnersTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory
    private let outside = FakeOutsideRunners()

    func testAnIdleOneIsFoundAndItsHelperStoppedBeforeItsVM() async throws {
        let tart = FakeTart()
        tart.strictMissing = true
        for name in ["kinhin-idle", "kinhin-step", "other"] { outside.seed(name) }
        for name in ["kinhin-step", "kinhin-vm"] { tart.seed(TartVM(name: name, source: "local", status: "running")) }
        let plan = try await CleanupPlan.plan(
            targets: .init(vms: true), tart: tart, baseImage: "tahoe-base", cacheRoot: root, outside: outside)
        XCTAssertEqual(plan.outsideRunners, ["kinhin-idle", "kinhin-step"])
        XCTAssertEqual(plan.vms, ["kinhin-vm"])
        XCTAssertTrue(plan.describe(willDelete: false).contains("kinhin-idle"))

        try await plan.execute(tart: tart, cacheRoot: root, outside: outside)
        XCTAssertTrue(tart.vms.isEmpty)
        XCTAssertEqual(Set(outside.specs.keys), ["other"])
        XCTAssertEqual(outside.events.prefix(2), ["stop:kinhin-idle", "remove:kinhin-idle"])
    }

    func testOnlyTheVMGroupIncludesThem() async throws {
        outside.seed("kinhin-idle")
        let plan = try await CleanupPlan.plan(
            targets: .init(cache: true), tart: nil, baseImage: "b",
            cacheRoot: root.appendingPathComponent("none-\(UUID().uuidString)"), outside: outside)
        XCTAssertTrue(plan.isEmpty)
    }

    func testAResetEndsTheirProcesses() async throws {
        outside.seed("kinhin-idle")
        var report = ResetReport()
        try await ResetEverything.removeVMsAndImages(
            CleanupPlan(), plan: ResetPlan(scope: .all, supportRoot: root), tart: FakeTart(), report: &report,
            outside: outside)
        XCTAssertEqual(outside.events, [], "nothing planned")
        var cleanup = CleanupPlan()
        cleanup.outsideRunners = ["kinhin-idle"]
        try await ResetEverything.removeVMsAndImages(
            cleanup, plan: ResetPlan(scope: .all, supportRoot: root), tart: FakeTart(), report: &report,
            outside: outside)
        XCTAssertEqual(outside.events, ["stop:kinhin-idle", "remove:kinhin-idle"])
        XCTAssertTrue(report.leftBehind.isEmpty)
    }
}
