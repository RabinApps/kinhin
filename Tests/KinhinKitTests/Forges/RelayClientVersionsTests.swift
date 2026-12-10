import XCTest

@testable import KinhinKit

final class RelayClientVersionsTests: XCTestCase {
    func testOrdering() {
        XCTAssertEqual(RelayVersion.compare("0.1.0", "0.1.0"), .orderedSame)
        XCTAssertEqual(RelayVersion.compare("0.0.1-beta-9", "0.1.0"), .orderedAscending)
        XCTAssertEqual(RelayVersion.compare("0.1.0-beta-9", "0.1.0"), .orderedAscending)
        XCTAssertEqual(RelayVersion.compare("0.1.0-beta-10", "0.1.0-beta-9"), .orderedDescending)
        XCTAssertEqual(RelayVersion.compare("v1.2", "1.2.0"), .orderedSame)
        XCTAssertEqual(RelayVersion.compare("1.9.3", "1.x"), .orderedAscending)
        XCTAssertEqual(RelayVersion.compare("2.0.0", "1.x"), .orderedDescending)
        XCTAssertNil(RelayVersion.compare("dev", "1.0.0"))
    }

    func testTheRangeFromTheVendoredContract() throws {
        let range = try XCTUnwrap(RelayClientRange(openAPI: RelayContract.document))
        XCTAssertEqual(range, RelayClientRange(min: "0.0.0", max: "1.x"))
        XCTAssertFalse(range.needsUpdate(kinhinVersion.current), "this kinhin must be able to connect")
        XCTAssertTrue(RelayClientRange(min: "0.1.0", max: nil).needsUpdate("0.0.1-beta-9"))
        XCTAssertFalse(RelayClientRange(min: "0.1.0", max: nil).needsUpdate("0.1.0"))
        XCTAssertFalse(range.isNewerThanServer("1.4.0"))
        XCTAssertTrue(range.isNewerThanServer("2.0.0"))
        XCTAssertFalse(range.needsUpdate("dev"), "an unreadable version is never blocked")
        XCTAssertNil(RelayClientRange(openAPI: ["info": ["title": "x"]]))
    }

    func testMachineInfoReadsATrialWhenPresent() throws {
        let info = RelayMachineInfo(json: [
            "machine": ["id": "m", "name": "Studio"], "trial": ["endsAt": "2026-12-10T12:00:00Z"],
        ])
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-08T13:00:00Z"))
        XCTAssertEqual(info.trialDaysLeft(now: now), 2)
        XCTAssertNil(RelayMachineInfo(json: ["machine": ["id": "m", "name": "Studio"]]).trialDaysLeft())
    }

    func testASelfHostAddressGetsHTTPOnlyOnThisMac() throws {
        XCTAssertEqual(RelayOnboarding.serverAddress(" localhost:3000 "), "http://localhost:3000")
        XCTAssertEqual(RelayOnboarding.serverAddress("127.0.0.1:3000"), "http://127.0.0.1:3000")
        XCTAssertEqual(RelayOnboarding.serverAddress("relay.example.com"), "https://relay.example.com")
        XCTAssertEqual(RelayOnboarding.serverAddress("http://localhost:3000"), "http://localhost:3000")
        XCTAssertEqual(
            try RelayCredentials.server(from: RelayOnboarding.serverAddress("localhost:3000")).absoluteString,
            "http://localhost:3000")
        XCTAssertThrowsError(try RelayCredentials.server(from: "http://relay.example.com"))
    }
}
