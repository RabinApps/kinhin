import XCTest

@testable import KinhinKit

/// The Linux service file; plain text, so it is tested on any host.
final class SystemdUnitTests: XCTestCase {
    func testUnitRunsTheDaemonAndRestartsIt() {
        let unit = Daemon.systemdUnit(binaryPath: "/usr/local/bin/kinhin")
        XCTAssertTrue(unit.contains("ExecStart=\"/usr/local/bin/kinhin\" daemon\n"))
        XCTAssertTrue(unit.contains("Restart=always\n"))
        XCTAssertTrue(unit.contains("WantedBy=default.target\n"))
    }

    func testAwkwardPathsSurviveTheRoundTrip() {
        let path = "/home/me/my \"tools\"/100%/$bin/back\\slash/kinhin"
        let unit = Daemon.systemdUnit(binaryPath: path)
        XCTAssertTrue(unit.contains("100%%/$$bin"))
        XCTAssertEqual(Daemon.systemdBinaryPath(unit: unit), path)
    }

    func testUnitPathFollowsXDGConfigHome() {
        XCTAssertEqual(
            Daemon.systemdUnitPath(environment: ["XDG_CONFIG_HOME": "/cfg"]).path, "/cfg/systemd/user/kinhin.service")
        XCTAssertTrue(Daemon.systemdUnitPath(environment: [:]).path.hasSuffix(".config/systemd/user/kinhin.service"))
    }
}
