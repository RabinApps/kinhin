import XCTest

@testable import KinhinKit
@testable import kinhin

/// `image prepare --container` carries the provision script: the config key by default, the flag wins.
final class ImageProvisionFlagTests: XCTestCase {
    func testContainerBakesCarryTheConfigScriptAndTheFlagWins() throws {
        let fromConfig = try ImageCommand.containerBakes(args: [], container: nil, provisionScript: "~/cfg.sh")
        XCTAssertEqual(fromConfig.first?.provisionScriptPath, "~/cfg.sh")
        let fromFlag = try ImageCommand.containerBakes(
            args: ["--provision-script", "/tmp/flag.sh"], container: nil, provisionScript: "~/cfg.sh")
        XCTAssertEqual(fromFlag.first?.provisionScriptPath, "/tmp/flag.sh")
        XCTAssertNil(try ImageCommand.containerBakes(args: [], container: nil).first?.provisionScriptPath)
    }
}
