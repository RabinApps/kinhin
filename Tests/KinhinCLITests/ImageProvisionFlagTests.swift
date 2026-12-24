import XCTest

@testable import KinhinKit
@testable import kinhin

/// `image prepare --container` takes its provision script from `container.provision_script` (never the macOS VM's
/// top-level `provision_script`), and the flag wins.
final class ImageProvisionFlagTests: XCTestCase {
    func testContainerBakesCarryTheSectionScriptAndTheFlagWins() throws {
        let section = KinhinConfig.ContainerConfig(image: "ci", provisionScript: "~/linux.sh")
        let fromConfig = try ImageCommand.containerBakes(args: [], container: section)
        XCTAssertEqual(fromConfig.first?.provisionScriptPath, "~/linux.sh")
        let fromFlag = try ImageCommand.containerBakes(
            args: ["--provision-script", "/tmp/flag.sh"], container: section)
        XCTAssertEqual(fromFlag.first?.provisionScriptPath, "/tmp/flag.sh")
        XCTAssertNil(try ImageCommand.containerBakes(args: [], container: nil).first?.provisionScriptPath)
    }

    func testTimeoutFlagWinsOverTheConfigAndIsOptional() throws {
        var config = KinhinConfig.default
        XCTAssertNil(try ImageCommand.bakeTimeout(args: [], config: config))
        config.imageBakeTimeout = 2700
        XCTAssertEqual(try ImageCommand.bakeTimeout(args: ["--docker"], config: config), 2700)
        XCTAssertEqual(try ImageCommand.bakeTimeout(args: ["--docker", "--timeout", "2h"], config: config), 7200)
        XCTAssertThrowsError(try ImageCommand.bakeTimeout(args: ["--timeout", "5s"], config: config)) { error in
            XCTAssertTrue(error.localizedDescription.contains("--timeout must be a duration"), "\(error)")
        }
    }
}
