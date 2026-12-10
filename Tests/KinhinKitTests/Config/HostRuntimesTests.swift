import XCTest

@testable import KinhinKit

/// A Linux host's pool rules, run on any host by saying which pools are available.
final class HostRuntimesTests: XCTestCase {
    private let linux: (RuntimeID) -> Bool = { $0 == .docker }

    private func config(_ yaml: String) throws -> KinhinConfig {
        try ConfigLoader.parse("version: 1\n" + yaml)
    }

    func testDockerBecomesTheDefaultWithoutARuntimesSection() throws {
        var cfg = try config("docker: { image: kinhin-ci-linux }\n")
        try ConfigLoader.applyHostRuntimes(&cfg, available: linux)
        XCTAssertEqual(cfg.runtimes?.defaultRuntime, .docker)
        XCTAssertEqual(cfg.tartEnabled, false)
    }

    func testMacPoolsAreRejected() throws {
        for yaml in [
            "max_runners: 2\n",
            "container: { image: kinhin-ci-linux }\ndocker: { image: kinhin-ci-linux }\n",
            "docker: { image: kinhin-ci-linux }\nruntimes: { default: tart }\n",
        ] {
            var cfg = try config(yaml)
            XCTAssertThrowsError(try ConfigLoader.applyHostRuntimes(&cfg, available: linux), yaml)
        }
    }
}
