import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// The "daemon runs another version" notice. Every outside call is replaced: no socket, launchctl or LaunchAgent.
@MainActor
final class DaemonMismatchTests: XCTestCase {
    private static let bundled = URL(fileURLWithPath: "/Applications/kinhin.app/Contents/Resources/bin/kinhin")

    private func detect(_ running: String?, agent: String?, cli: URL? = bundled) -> DaemonMismatch? {
        DaemonMismatch.detect(
            runningVersion: running, appVersion: "2.0.0", agentBinary: agent, bundledCLI: cli,
            isReadOnly: { _ in false })
    }

    func testMatchingVersionsSayNothing() {
        XCTAssertNil(detect("2.0.0", agent: Self.bundled.path))
    }

    func testTheActionDependsOnWhatTheAgentRuns() {
        XCTAssertEqual(detect("1.0.0", agent: Self.bundled.path)?.action, .restart)
        XCTAssertEqual(detect("1.0.0", agent: "/opt/homebrew/opt/kinhin-cli/bin/kinhin")?.action, .repoint)
        XCTAssertNil(detect("1.0.0", agent: nil)?.action, "a daemon run by hand is not ours to restart")
        XCTAssertNil(detect("1.0.0", agent: "/x/kinhin", cli: nil)?.action)
    }

    func testAnOlderDaemonThatReportsNoVersionIsStillAMismatch() {
        XCTAssertEqual(
            detect(nil, agent: nil)?.message, "The background daemon runs an older build than this app (2.0.0).")
    }

    private func controller(agent: String) -> FleetController {
        let fleet = FleetController()
        fleet.environment.daemonProbe = { false }
        fleet.environment.daemonPing = { _ in PingReply(pong: true, protocolVersion: 1, version: "0.0.1") }
        fleet.environment.daemonAgentBinary = { agent }
        fleet.environment.bundledCLI = { Self.bundled }
        return fleet
    }

    func testRestartRunsOnceAndClearsTheNotice() async {
        let fleet = controller(agent: Self.bundled.path)
        let restarts = Counter()
        fleet.environment.restartDaemon = { await restarts.add("restart") }
        await fleet.checkDaemonVersion(RPCClient(socketURL: URL(fileURLWithPath: "/nonexistent.sock")))
        XCTAssertTrue(fleet.statusLine.contains("this app is \(kinhinVersion.current)"))

        await fleet.fixDaemonMismatch()

        let calls = await restarts.calls
        XCTAssertEqual(calls, ["restart"])
        XCTAssertNil(fleet.daemonMismatch)
        XCTAssertEqual(fleet.daemonRestart, .idle)
    }

    func testAFailedRepointKeepsTheNoticeAndSaysWhy() async {
        let fleet = controller(agent: "/usr/local/bin/other-kinhin")
        fleet.environment.repointDaemon = { _ in throw Daemon.DaemonError.restartFailed("nope") }
        await fleet.checkDaemonVersion(RPCClient(socketURL: URL(fileURLWithPath: "/nonexistent.sock")))

        await fleet.fixDaemonMismatch()

        XCTAssertEqual(fleet.daemonMismatch?.action, .repoint)
        guard case .failed = fleet.daemonRestart else { return XCTFail("\(fleet.daemonRestart)") }
    }

    func testRepointingInstallsInPlaceOfTheRestartCommand() async throws {
        let shell = RecordingShell()
        _ = try await RepointShell(cli: "/a/kinhin", base: shell).run(
            ["/bin/launchctl", "kickstart"], cwd: nil, timeout: 1)
        let argv = await shell.recorded.calls
        XCTAssertEqual(argv, ["/a/kinhin daemon install"])
    }

    private actor Counter {
        private(set) var calls: [String] = []
        func add(_ call: String) { calls.append(call) }
    }

    private struct RecordingShell: ShellRunning {
        let recorded = Counter()

        func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
            await recorded.add(argv.joined(separator: " "))
            return ShellResult(exitCode: 0, stdout: "", stderr: "")
        }
    }
}
