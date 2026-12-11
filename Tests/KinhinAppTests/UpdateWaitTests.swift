import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// An update's relaunch waits for the in-process fleet, which a fake stands in for.
@MainActor
final class UpdateWaitTests: XCTestCase {
    private actor FakeFleet: DrainingFleet {
        private var current = FleetStatus()
        private(set) var draining = false

        private var running: Int? = 0

        func set(_ records: [VMRecord], running: Int? = 0) {
            current.records = records
            self.running = running
        }

        private var forgeIsSlow = false
        func holdAnswers() { forgeIsSlow = true }

        func runningJobCount() async -> Int? {
            // Long enough to outlast the test; cancelling the wait ends it.
            if forgeIsSlow { try? await Task.sleep(for: .seconds(60)) }
            return running
        }

        func setDraining(_ value: Bool) async { draining = value }
        func status(includeUsage: Bool) async -> FleetStatus { current }
    }

    private var updates: UpdateController!
    private var fleet: FakeFleet!
    private var installs = 0
    private var shown = 0

    override func setUp() async throws {
        try await super.setUp()
        updates = UpdateController()
        fleet = FakeFleet()
        installs = 0
        shown = 0
        updates.drainTarget = { [fleet] in fleet }
        updates.onWaitStarted = { [weak self] in self?.shown += 1 }
        updates.waitPollInterval = .milliseconds(5)
        updates.jobCheckInterval = .zero
    }

    override func tearDown() async throws {
        updates.waitTask?.cancel()
        updates = nil
        fleet = nil
        try await super.tearDown()
    }

    private func postpone() -> Bool {
        updates.postponeRelaunch(version: "9.9.9") { [weak self] in self?.installs += 1 }
    }

    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<400 where !condition() { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(condition())
    }

    func testBlockersCountJobsAndStartingInstances() {
        var twoJobs = VMRecord(id: "a", phase: .busy)
        twoJobs.runningJobs = [
            RunningJobStamp(runner: "a-r1", job: "build"), RunningJobStamp(runner: "a-r2", job: "test"),
        ]
        let records = [
            twoJobs, VMRecord(id: "b", phase: .busy), VMRecord(id: "c", phase: .booting),
            VMRecord(id: "d", phase: .ready), VMRecord(id: "e", phase: .failed),
        ]
        XCTAssertEqual(RelaunchBlockers(records: records), RelaunchBlockers(jobs: 3, starting: 1))
    }

    func testBlockersCountAPersistentRunnersJobWhileItStaysReady() {
        var working = VMRecord(id: "a", phase: .ready)
        working.runningJobs = [RunningJobStamp(runner: "a-r1", job: "build")]
        XCTAssertEqual(RelaunchBlockers(records: [working]), RelaunchBlockers(jobs: 1))
    }

    func testWithoutAnInProcessEngineSparkleRelaunchesAtOnce() {
        updates.drainTarget = { nil }  // a daemon runs the fleet, or nothing does
        XCTAssertFalse(postpone())
        XCTAssertNil(updates.wait)
    }

    func testAnIdleFleetInstallsWithoutShowingAWait() async throws {
        XCTAssertTrue(postpone())
        try await until { installs == 1 }
        XCTAssertNil(updates.wait)
        XCTAssertEqual(shown, 0)
        let draining = await fleet.draining
        XCTAssertTrue(draining)
    }

    func testARunningJobHoldsTheRelaunchUntilItEnds() async throws {
        await fleet.set([VMRecord(id: "a", phase: .busy)])
        XCTAssertTrue(postpone())
        try await until { updates.wait?.blockers == RelaunchBlockers(jobs: 1) }
        XCTAssertEqual(installs, 0)

        await fleet.set([])
        try await until { installs == 1 }
        XCTAssertNil(updates.wait)
        XCTAssertEqual(shown, 1)
    }

    func testUpdateNowInstallsOnceWithoutWaiting() async throws {
        await fleet.set([VMRecord(id: "a", phase: .busy)])
        XCTAssertTrue(postpone())
        try await until { updates.wait != nil }

        updates.updateNow()
        updates.updateNow()

        XCTAssertEqual(installs, 1)
        XCTAssertNil(updates.wait)
    }

    func testIdleVMsAreNotTrustedWhileTheForgeCannotSayWhatRuns() async throws {
        await fleet.set([VMRecord(id: "a", phase: .ready)], running: nil)
        XCTAssertTrue(postpone())
        try await until { updates.wait != nil }
        XCTAssertNil(updates.wait?.blockers, "checking, with nothing known to be running")
        XCTAssertEqual(installs, 0)

        await fleet.set([VMRecord(id: "a", phase: .ready)])
        try await until { installs == 1 }
    }

    func testAJobTheRecordsDoNotShowYetStillHoldsTheRelaunch() async throws {
        await fleet.set([VMRecord(id: "a", phase: .ready)], running: 1)
        XCTAssertTrue(postpone())
        try await until { updates.wait?.blockers == RelaunchBlockers(jobs: 1) }
        XCTAssertEqual(installs, 0)

        await fleet.set([VMRecord(id: "a", phase: .ready)])
        try await until { installs == 1 }
    }

    func testTheWaitShowsWhileASlowForgeIsStillAnswering() async throws {
        await fleet.set([VMRecord(id: "a", phase: .ready)])
        await fleet.holdAnswers()
        XCTAssertTrue(postpone())
        try await until { updates.wait != nil }
        XCTAssertNil(updates.wait?.blockers)
        XCTAssertEqual(shown, 1)

        updates.updateNow()
        XCTAssertEqual(installs, 1)
    }

    func testAnInstallThatFailsLiftsTheDrain() async throws {
        XCTAssertTrue(postpone())
        try await until { installs == 1 }

        updates.handleCycleFinished(error: NSError(domain: "test", code: 1))
        await updates.releaseTask?.value

        let draining = await fleet.draining
        XCTAssertFalse(draining)
    }

    func testACycleThatEndsDuringTheWaitDropsIt() async throws {
        await fleet.set([VMRecord(id: "a", phase: .busy)])
        XCTAssertTrue(postpone())
        try await until { updates.wait != nil }

        updates.handleCycleFinished(error: NSError(domain: "test", code: 1))
        await updates.releaseTask?.value

        XCTAssertNil(updates.wait)
        XCTAssertEqual(installs, 0)
        let draining = await fleet.draining
        XCTAssertFalse(draining)
    }

    func testTheMenuOffersToUpdateNow() async throws {
        let delegate = AppDelegate()
        let menu = delegate.buildMenu()
        delegate.menu = menu
        await fleet.set([VMRecord(id: "a", phase: .busy)])
        var installed = false
        delegate.updates.drainTarget = { [fleet] in fleet }
        delegate.updates.waitPollInterval = .milliseconds(5)
        _ = delegate.updates.postponeRelaunch(version: "9.9.9") { installed = true }
        try await until { delegate.updates.wait != nil }

        delegate.refreshUpdateItems()
        let item = try XCTUnwrap(menu.items.first { $0.identifier?.rawValue == "updateItem" })
        XCTAssertEqual(item.title, "Update Now — kinhin 9.9.9 is waiting")
        XCTAssertFalse(item.isHidden)

        delegate.updateItemClicked()
        XCTAssertTrue(installed)
    }
}
