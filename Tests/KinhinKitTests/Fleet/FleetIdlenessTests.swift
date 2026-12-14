import XCTest

@testable import KinhinKit

final class FleetIdlenessTests: XCTestCase {
    func testAnEmptyFleetWithAnEmptyQueueIsIdle() {
        XCTAssertTrue(FleetIdleness.isIdle(phases: [], queuedJobs: 0))
    }

    func testReadyAndWarmInstancesAreIdle() {
        XCTAssertTrue(FleetIdleness.isIdle(phases: [.ready, .warm, .failed], queuedJobs: 0))
    }

    func testABusyRunnerMakesTheFleetBusy() {
        XCTAssertFalse(FleetIdleness.isIdle(phases: [.ready, .busy], queuedJobs: 0))
    }

    func testASpawnInFlightMakesTheFleetBusy() {
        for phase: VMPhase in [.cloning, .booting, .registering] {
            XCTAssertFalse(FleetIdleness.isIdle(phases: [phase], queuedJobs: 0), "\(phase)")
        }
    }

    func testATeardownInFlightMakesTheFleetBusy() {
        XCTAssertFalse(FleetIdleness.isIdle(phases: [.ready, .deleting], queuedJobs: 0))
    }

    func testQueuedWorkMakesTheFleetBusy() {
        XCTAssertFalse(FleetIdleness.isIdle(phases: [.ready], queuedJobs: 3))
    }

    func testARunningJobOnAReadyRunnerMakesTheFleetBusy() {
        XCTAssertFalse(FleetIdleness.isIdle(phases: [.ready], queuedJobs: 0, runningJobs: 1))
    }

    func testAnUnknownQueueIsNotIdle() {
        XCTAssertFalse(FleetIdleness.isIdle(phases: [.ready], queuedJobs: nil))
    }
}
