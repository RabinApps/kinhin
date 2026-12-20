import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A host's pool rules. Each test names the host it describes, so the result does not depend on the machine running it.
final class HostRuntimesTests: XCTestCase {
    private func config(_ yaml: String, host: HostFacts) throws -> KinhinConfig {
        try ConfigLoader.parse("version: 1\n" + yaml, host: host)
    }

    func testDockerBecomesTheDefaultWithoutARuntimesSection() throws {
        let cfg = try config("docker: { image: kinhin-ci-linux }\n", host: .linux)
        XCTAssertEqual(cfg.runtimes?.defaultRuntime, .docker)
        XCTAssertEqual(cfg.tartEnabled, false)
    }

    func testMacPoolsAreRejectedOnALinuxHost() {
        for yaml in [
            "max_runners: 2\n",
            "container: { image: kinhin-ci-linux }\ndocker: { image: kinhin-ci-linux }\n",
            "docker: { image: kinhin-ci-linux }\nruntimes: { default: tart }\n",
        ] {
            XCTAssertThrowsError(try config(yaml, host: .linux), yaml)
        }
    }

    func testTheSameConfigIsAcceptedOnAMac() throws {
        XCTAssertNoThrow(
            try config("docker: { image: kinhin-ci-linux }\nruntimes: { default: tart }\n", host: .macOS()))
        XCTAssertNoThrow(try config("max_runners: 2\n", host: .macOS()))
    }

    func testAvailabilityFollowsTheHostOS() {
        XCTAssertTrue(RuntimeID.docker.isAvailable(on: .linux))
        XCTAssertFalse(RuntimeID.tart.isAvailable(on: .linux))
        XCTAssertFalse(RuntimeID.appleContainer.isAvailable(on: .linux))
        XCTAssertTrue(RuntimeID.tart.isAvailable(on: .macOS()))
        XCTAssertTrue(RuntimeID.docker.isAvailable(on: .macOS()))
    }

    func testPlatformDefaultFollowsTheHostOS() {
        XCTAssertEqual(RuntimeID.platformDefault(on: .linux), .docker)
        XCTAssertEqual(RuntimeID.platformDefault(on: .macOS()), .tart)
    }
}
