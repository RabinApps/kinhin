import XCTest

@testable import KinhinKit

final class ReleaseVersionTests: XCTestCase {
    func testOrderingMatchesTheBundleVersions() throws {
        let ordered = ["0.0.1-beta-2", "0.0.1-beta-9", "0.0.1-beta-10", "0.0.1", "0.0.2-beta-1", "0.2.0", "0.10.0"]
        let versions = try ordered.map { try XCTUnwrap(ReleaseVersion($0)) }
        for (older, newer) in zip(versions, versions.dropFirst()) {
            XCTAssertLessThan(older, newer)
            XCTAssertFalse(newer < older)
        }
    }

    func testOnlyReleaseVersionsParse() {
        XCTAssertEqual(ReleaseVersion("v1.2.3-beta-4")?.tag, "v1.2.3-beta-4")
        for text in ["", "1.2", "1.2.3-rc-1", "1.2.3-beta-", "1.2.x", "1.2.3-beta-1-beta-2", "-1.2.3", "1.+2.3"] {
            XCTAssertNil(ReleaseVersion(text), text)
        }
    }
}
