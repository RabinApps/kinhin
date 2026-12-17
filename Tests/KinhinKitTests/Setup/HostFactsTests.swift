import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class HostFactsTests: XCTestCase {
    func testCurrentReportsThisBinaryOS() {
        #if os(macOS)
            XCTAssertEqual(HostFacts.current().os, .macOS)
        #else
            XCTAssertEqual(HostFacts.current().os, .linux)
        #endif
    }

    func testMacFixtureCarriesVersionAndArchitecture() {
        let apple = HostFacts.macOS(15)
        XCTAssertEqual(apple.os, .macOS)
        XCTAssertEqual(apple.arch, .arm64)
        XCTAssertTrue(apple.arm64)
        XCTAssertEqual(apple.osVersion.majorVersion, 15)

        let intel = HostFacts.macOS(14, arm64: false)
        XCTAssertEqual(intel.arch, .x86_64)
        XCTAssertFalse(intel.arm64)
    }

    func testLinuxFixtureIsAnX86LinuxHost() {
        let linux = HostFacts.linux
        XCTAssertEqual(linux.os, .linux)
        XCTAssertEqual(linux.arch, .x86_64)
    }
}
