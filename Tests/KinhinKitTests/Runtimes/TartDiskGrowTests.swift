import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `vm.disk_gb`: a Tart VM's virtual disk grows to the configured size when it is cloned or recovered, and is never
/// shrunk (Tart cannot shrink a disk).
final class TartDiskGrowTests: XCTestCase {
    private let route = RepoRoute(repo: "acme/widgets", image: "tahoe-base", ephemeral: true, bootTimeout: 300)

    private func runtime(_ tart: FakeTart, diskGB: Int?) -> TartRuntime {
        TartRuntime(
            tart: tart, bootTimeout: { 300 }, cpuCount: { 6 }, memoryMB: { 12 * 1024 }, diskGB: { diskGB })
    }

    func testFreshCloneGrowsToConfiguredDisk() async throws {
        let tart = FakeTart()
        tart.setCloneDiskGB(50)

        try await runtime(tart, diskGB: 120).provision(id: "kinhin-1", route: route)

        XCTAssertEqual(tart.growCalls.count, 1)
        XCTAssertEqual(tart.growCalls.first?.name, "kinhin-1")
        XCTAssertEqual(tart.growCalls.first?.diskGB, 120)
        // The disk is grown while the clone is still stopped: after cpu/memory, before the first boot.
        XCTAssertEqual(tart.provisionEvents, ["clone:kinhin-1", "set:kinhin-1", "grow:kinhin-1", "run:kinhin-1"])
    }

    func testCloneLargerThanTargetIsLeftAlone() async throws {
        let tart = FakeTart()
        tart.setCloneDiskGB(140)

        try await runtime(tart, diskGB: 120).provision(id: "kinhin-1", route: route)

        XCTAssertTrue(tart.growCalls.isEmpty, "Tart cannot shrink, and a larger disk must not be touched")
        XCTAssertEqual(tart.runCalls, ["kinhin-1"])
    }

    func testCloneEqualToTargetIsLeftAlone() async throws {
        let tart = FakeTart()
        tart.setCloneDiskGB(120)

        try await runtime(tart, diskGB: 120).provision(id: "kinhin-1", route: route)

        XCTAssertTrue(tart.growCalls.isEmpty)
    }

    func testNoConfiguredDiskNeverGrows() async throws {
        let tart = FakeTart()
        tart.setCloneDiskGB(50)

        try await runtime(tart, diskGB: nil).provision(id: "kinhin-1", route: route)

        XCTAssertTrue(tart.growCalls.isEmpty, "without vm.disk_gb the image's size stays")
    }

    func testUnknownListedDiskSkipsGrowRatherThanGuessing() async throws {
        let tart = FakeTart()
        tart.setCloneDiskGB(nil)

        try await runtime(tart, diskGB: 120).provision(id: "kinhin-1", route: route)

        XCTAssertTrue(tart.growCalls.isEmpty, "a VM whose size tart does not report is not grown blind")
    }

    func testRecoveringAStoppedVMGrowsIt() async throws {
        let tart = FakeTart()
        tart.seed(TartVM(name: "kinhin-1", source: "tahoe-base", status: "stopped", diskGB: 50))

        try await runtime(tart, diskGB: 120).provision(id: "kinhin-1", route: route)

        XCTAssertEqual(tart.growCalls.map(\.diskGB), [120])
        XCTAssertEqual(tart.runCalls, ["kinhin-1"])
    }

    func testRunningVMIsNotTouchedOnRecovery() async throws {
        let tart = FakeTart()
        tart.seed(TartVM(name: "kinhin-1", source: "tahoe-base", status: "running", diskGB: 50))

        try await runtime(tart, diskGB: 120).provision(id: "kinhin-1", route: route)

        XCTAssertTrue(tart.growCalls.isEmpty, "a running VM keeps the size it started with")
        XCTAssertTrue(tart.runCalls.isEmpty)
    }

    func testGrowFailureStopsProvisioningBeforeBoot() async throws {
        let tart = FakeTart()
        tart.setCloneDiskGB(50)
        tart.failNext("grow", stderr: "disk too large")

        do {
            try await runtime(tart, diskGB: 120).provision(id: "kinhin-1", route: route)
            XCTFail("a failed grow must surface, not boot a VM at the wrong size")
        } catch {
            XCTAssertTrue(tart.runCalls.isEmpty)
        }
    }

    // MARK: - The real controller's argv

    func testGrowRunsTartSetWithDiskSize() async throws {
        let shell = FakeShell()
        let tart = try TartController(configuredPath: "/usr/bin/true", shell: shell)

        try await tart.grow(name: "kinhin-1", diskGB: 120)

        XCTAssertEqual(Array(shell.calls.last?.suffix(4) ?? []), ["set", "kinhin-1", "--disk-size", "120"])
    }

    func testOnlyAForcedStopCutsTheTimeToShutDown() async throws {
        let shell = FakeShell()
        let tart = try TartController(configuredPath: "/usr/bin/true", shell: shell)
        try await tart.stop(name: "kinhin-1")
        XCTAssertEqual(shell.calls.last?.suffix(2), ["stop", "kinhin-1"])
        try await tart.forceStop(name: "kinhin-1")
        XCTAssertEqual(shell.calls.last?.suffix(4), ["stop", "kinhin-1", "--timeout", "1"])
    }
}
