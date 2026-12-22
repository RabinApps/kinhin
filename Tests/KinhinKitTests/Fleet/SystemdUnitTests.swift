import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The Linux service file; plain text, so it is tested on any host.
final class SystemdUnitTests: XCTestCase {
    func testUnitRunsTheDaemonAndRestartsIt() {
        let unit = Daemon.systemdUnit(binaryPath: "/usr/local/bin/kinhin")
        XCTAssertTrue(unit.contains("ExecStart=\"/usr/local/bin/kinhin\" daemon\n"))
        XCTAssertTrue(unit.contains("Restart=always\n"))
        XCTAssertTrue(unit.contains("WantedBy=default.target\n"))
    }

    func testPathsWithSpacesPercentAndDollarSurviveTheRoundTrip() throws {
        let path = "/home/me/my tools/100%/$bin/kinhin"
        try Daemon.requireSystemdPath(path)
        let unit = Daemon.systemdUnit(binaryPath: path)
        XCTAssertTrue(unit.contains("ExecStart=\"/home/me/my tools/100%%/$bin/kinhin\" daemon\n"), unit)
        XCTAssertEqual(Daemon.systemdBinaryPath(unit: unit), path)
    }

    /// A line break in the path would turn the rest of it into unit settings; nothing is written or run for one.
    func testAPathThatWouldAddUnitLinesIsRefusedBeforeAnythingRuns() async {
        for path in [
            "/opt/a\nExecStartPre=/tmp/evil\n/kinhin", "/opt/a\rb/kinhin", "/opt/a\u{1B}b/kinhin", "/opt/a\"b/kinhin",
            "/opt/a'b/kinhin", "/opt/a\\b/kinhin",
        ] {
            let shell = FakeShell()
            do {
                try await Daemon.installSystemdService(binaryPath: path, shell: shell)
                XCTFail("accepted \(path.debugDescription)")
            } catch {
                XCTAssertEqual(error as? Daemon.DaemonError, .unusableServicePath(path))
            }
            XCTAssertEqual(shell.calls, [])
        }
    }

    func testSystemctlIsRunByAbsolutePath() {
        XCTAssertTrue(Daemon.systemctl[0].hasPrefix("/"))
        XCTAssertFalse(Daemon.systemctl.contains("/usr/bin/env"), "env would look through the caller's PATH")
    }

    func testUnitPathFollowsXDGConfigHome() {
        XCTAssertEqual(
            Daemon.systemdUnitPath(environment: ["XDG_CONFIG_HOME": "/cfg"]).path, "/cfg/systemd/user/kinhin.service")
        XCTAssertTrue(Daemon.systemdUnitPath(environment: [:]).path.hasSuffix(".config/systemd/user/kinhin.service"))
    }
}
