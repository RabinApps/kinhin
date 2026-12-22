import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A drain taken over RPC must never outlast its waiter.
final class DrainTests: XCTestCase {
    func testALeasedHoldLapsesAndAnInProcessOneDoesNot() {
        XCTAssertTrue(DrainHold().isActive)
        XCTAssertTrue(DrainHold(expires: SuspendingClock.now + .seconds(60)).isActive)
        XCTAssertFalse(DrainHold(expires: SuspendingClock.now - .seconds(1)).isActive)
    }

    func testTheStatusReportSaysDraining() {
        var status = FleetStatus(running: true)
        XCTAssertFalse(FleetStatusFormatter.report(status).contains("draining"))
        status.draining = true
        XCTAssertTrue(FleetStatusFormatter.report(status).contains("draining:"))
    }
}
