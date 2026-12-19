import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class LinuxTemplateTests: XCTestCase {
    /// The Linux starter config is valid on any host once an account is filled in.
    func testStarterConfigLoadsAndRunsJobsInDocker() throws {
        let yaml = ConfigLoader.linuxTemplate(platform: .amd64)
            .replacingOccurrences(of: "# accounts:", with: "accounts:")
            .replacingOccurrences(of: "#   - name: github\n", with: "  - name: github\n")
            .replacingOccurrences(of: "#     forge: github\n", with: "    forge: github\n")
            .replacingOccurrences(of: "#     scope: \"your-org/your-repo\"", with: "    scope: \"acme/app\"")
        let config = try ConfigLoader.parse(yaml, host: .macOS())
        XCTAssertEqual(config.runtimes?.defaultRuntime, .docker)
        XCTAssertEqual(config.labels, ["self-hosted", "linux", "x64"])
        XCTAssertEqual(config.docker?.image, "kinhin-ci-linux")
    }
}
