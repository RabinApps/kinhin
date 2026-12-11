import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The upgrade rule: a daemon from another build (or one too old to report a version) is restarted.
final class DaemonRestartTests: XCTestCase {
    func testSameVersionNeedsNoRestart() {
        XCTAssertFalse(Daemon.needsRestart(runningVersion: "0.0.1-beta-2", current: "0.0.1-beta-2"))
    }

    func testAnotherVersionNeedsARestart() {
        XCTAssertTrue(Daemon.needsRestart(runningVersion: "0.0.1-beta-1", current: "0.0.1-beta-2"))
    }

    func testADaemonThatReportsNoVersionIsStale() {
        // Daemons that predate the version field omit it; they still run the old binary.
        XCTAssertTrue(Daemon.needsRestart(runningVersion: nil, current: "0.0.1-beta-2"))
    }

    func testARunningJobIsADaemonStillStarting() {
        let output = "gui/501/dev.kinhin.daemon = {\n\tactive count = 1\n\tstate = running\n\tpid = 4242\n}"
        XCTAssertTrue(Daemon.jobIsRunning(printOutput: output))
    }

    func testAJobThatIsNotRunningIsNotStarting() {
        // A nested section's own `state = running` must not make a waiting job look alive.
        let output =
            "gui/501/dev.kinhin.daemon = {\n\tstate = waiting\n\tevent triggers = {\n\t\tstate = running\n\t}\n}"
        XCTAssertFalse(Daemon.jobIsRunning(printOutput: output))
        XCTAssertFalse(Daemon.jobIsRunning(printOutput: ""))
    }

    func testMissingBinaryPathsCannotTriggerARestart() {
        let current = URL(fileURLWithPath: "/Applications/kinhin.app/Contents/Resources/bin/kinhin")
        XCTAssertFalse(Daemon.targetsCurrentBinary(nil, currentBinaryURL: current))
        XCTAssertFalse(Daemon.targetsCurrentBinary("", currentBinaryURL: current))
        XCTAssertFalse(Daemon.targetsCurrentBinary(current.path, currentBinaryURL: nil))
    }

    func testAnAgentPointingAtAnotherInstallationCannotRestart() {
        let current = URL(fileURLWithPath: "/Applications/kinhin.app/Contents/Resources/bin/kinhin")
        XCTAssertFalse(Daemon.targetsCurrentBinary("/opt/homebrew/bin/kinhin", currentBinaryURL: current))
    }

    func testCurrentAppBinaryAndSymlinksToItCanRestart() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-restart-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let binary = root.appendingPathComponent("kinhin.app/Contents/Resources/bin/kinhin")
        try FileManager.default.createDirectory(
            at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: binary)
        let link = root.appendingPathComponent("kinhin")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: binary)

        XCTAssertTrue(Daemon.targetsCurrentBinary(binary.path, currentBinaryURL: binary))
        XCTAssertTrue(Daemon.targetsCurrentBinary(link.path, currentBinaryURL: binary))
    }

    // MARK: - Restart

    /// Answers `status` with each of `statuses` in turn, then with the last, and records what was sent.
    private final class FakeDaemon: Sendable {
        private let statuses: Mutex<[FleetStatus]>
        private let log = Mutex<[RPCMethod]>([])
        private let rejected: Set<RPCMethod>

        init(_ statuses: [FleetStatus], rejecting: Set<RPCMethod> = []) {
            self.statuses = Mutex(statuses)
            self.rejected = rejecting
        }

        var sent: [RPCMethod] { log.withLock { $0 } }

        var link: Daemon.RestartLink {
            Daemon.RestartLink(
                status: {
                    self.statuses.withLock { $0.count > 1 ? $0.removeFirst() : $0[0] }
                },
                send: { method in
                    self.log.withLock { $0.append(method) }
                    if self.rejected.contains(method) { throw RPCError.rejected("unknown method") }
                })
        }
    }

    private func handoffURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-handoff-\(UUID().uuidString).json")
    }

    private func booting() -> FleetStatus {
        FleetStatus(running: true, records: [VMRecord(id: "kinhin-1", phase: .booting, createdAt: Date())])
    }

    func testRestartDrainsAndWaitsForInstancesStillStarting() async throws {
        let daemon = FakeDaemon([booting(), booting(), FleetStatus(running: true)])
        let shell = FakeShell()
        let url = handoffURL()
        defer { RestartHandoff.remove(at: url) }

        try await Daemon.restart(
            drainTimeout: .seconds(30), shell: shell, link: daemon.link, handoffURL: url,
            pollInterval: .milliseconds(1))

        XCTAssertEqual(daemon.sent, [.drain, .drain], "the drain is renewed while it waits")
        XCTAssertEqual(shell.calls.count, 1)
        let handoff = RestartHandoff.take(from: url)
        XCTAssertEqual(handoff?.paused, false)
        XCTAssertEqual(handoff?.stopped, false)
        XCTAssertNil(RestartHandoff.take(from: url), "a handoff is read once")
    }

    private func busy(tasks: Int) -> FleetStatus {
        var status = FleetStatus(running: true)
        status.runningTasks = tasks
        return status
    }

    func testRestartWaitsForRunningTasks() async throws {
        let daemon = FakeDaemon([busy(tasks: 2), busy(tasks: 1), busy(tasks: 0)])
        let shell = FakeShell()
        let url = handoffURL()
        defer { RestartHandoff.remove(at: url) }

        try await Daemon.restart(
            drainTimeout: .seconds(30), shell: shell, link: daemon.link, handoffURL: url,
            pollInterval: .milliseconds(1))

        XCTAssertEqual(daemon.sent, [.drain, .drain])
        XCTAssertEqual(shell.calls.count, 1)
    }

    func testATaskOutlastingTheDrainStopsTheRestart() async throws {
        let daemon = FakeDaemon([busy(tasks: 1)])
        let shell = FakeShell()
        let url = handoffURL()

        do {
            try await Daemon.restart(
                drainTimeout: .milliseconds(20), shell: shell, link: daemon.link, handoffURL: url,
                pollInterval: .milliseconds(5))
            XCTFail("a restart that would lose a task must throw")
        } catch Daemon.DaemonError.tasksStillRunning(let count) {
            XCTAssertEqual(count, 1)
        }
        XCTAssertEqual(daemon.sent.last, .undrain)
        XCTAssertTrue(shell.calls.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testAForcedRestartCancelsTasksInsteadOfWaiting() async throws {
        let daemon = FakeDaemon([busy(tasks: 1)])
        let shell = FakeShell()
        let url = handoffURL()
        defer { RestartHandoff.remove(at: url) }

        try await Daemon.restart(drainTimeout: nil, shell: shell, link: daemon.link, handoffURL: url)

        XCTAssertEqual(daemon.sent, [.drain, .cancelTasks])
        XCTAssertEqual(shell.calls.count, 1)
    }

    func testAStopOrPauseDuringTheDrainIsHandedOver() async throws {
        let daemon = FakeDaemon([booting(), booting(), FleetStatus(running: false, paused: true)])
        let url = handoffURL()
        defer { RestartHandoff.remove(at: url) }

        try await Daemon.restart(
            drainTimeout: .seconds(30), shell: FakeShell(), link: daemon.link, handoffURL: url,
            pollInterval: .milliseconds(1))

        let handoff = RestartHandoff.take(from: url)
        XCTAssertEqual(handoff?.paused, true)
        XCTAssertEqual(handoff?.stopped, true)
    }

    func testADaemonThatCannotDrainIsPausedButNotHandedOverAsPaused() async throws {
        // The status after the pause reports it.
        let daemon = FakeDaemon(
            [FleetStatus(running: true), FleetStatus(running: true, paused: true)], rejecting: [.drain])
        let url = handoffURL()
        defer { RestartHandoff.remove(at: url) }

        try await Daemon.restart(drainTimeout: .seconds(30), shell: FakeShell(), link: daemon.link, handoffURL: url)

        XCTAssertEqual(daemon.sent, [.drain, .pause])
        XCTAssertEqual(RestartHandoff.take(from: url)?.paused, false)
    }

    func testAForcedRestartKeepsAPausedStoppedFleetThatWay() async throws {
        let daemon = FakeDaemon([FleetStatus(running: false, paused: true)])
        let url = handoffURL()
        defer { RestartHandoff.remove(at: url) }

        try await Daemon.restart(drainTimeout: nil, shell: FakeShell(), link: daemon.link, handoffURL: url)

        XCTAssertEqual(daemon.sent, [])
        let handoff = RestartHandoff.take(from: url)
        XCTAssertEqual(handoff?.paused, true)
        XCTAssertEqual(handoff?.stopped, true)
    }

    func testAFailedRestartReleasesTheDrainAndLeavesNoHandoff() async throws {
        let daemon = FakeDaemon([FleetStatus(running: true)])
        let shell = FakeShell()
        shell.failAll = "no such service"
        let url = handoffURL()

        do {
            try await Daemon.restart(drainTimeout: .seconds(30), shell: shell, link: daemon.link, handoffURL: url)
            XCTFail("a refused restart must throw")
        } catch {
            XCTAssertTrue(error is Daemon.DaemonError)
        }
        XCTAssertEqual(daemon.sent, [.drain, .undrain])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testACancelledRestartReleasesTheDrain() async throws {
        let daemon = FakeDaemon([booting()])
        let shell = FakeShell()
        let url = handoffURL()
        let restart = Task {
            try await Daemon.restart(
                drainTimeout: .seconds(30), shell: shell, link: daemon.link, handoffURL: url,
                pollInterval: .milliseconds(5))
        }
        for _ in 0..<400 where daemon.sent.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        restart.cancel()

        do {
            try await restart.value
            XCTFail("a cancelled restart must throw")
        } catch is CancellationError {}
        XCTAssertEqual(daemon.sent.first, .drain)
        XCTAssertEqual(daemon.sent.last, .undrain)
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testAFleetThatFailedToStartIsNotHandedOverAsStopped() async throws {
        var failed = FleetStatus(running: false)
        failed.setAlert("startup", "no forge is reachable")
        let url = handoffURL()
        defer { RestartHandoff.remove(at: url) }

        try await Daemon.restart(
            drainTimeout: nil, shell: FakeShell(), link: FakeDaemon([failed]).link, handoffURL: url)

        XCTAssertEqual(RestartHandoff.take(from: url)?.stopped, false)
    }

    func testAnOldHandoffIsIgnored() throws {
        let url = handoffURL()
        try RestartHandoff(paused: true, stopped: true, writtenAt: Date(timeIntervalSinceNow: -3600)).write(to: url)
        XCTAssertNil(RestartHandoff.take(from: url))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    // MARK: - Paths that survive an upgrade

    func testVersionedInstallFoldersBecomeTheLinkThatMoves() {
        XCTAssertEqual(
            Daemon.stableBinaryPath("/opt/homebrew/Cellar/kinhin-cli/0.0.1-beta-10/bin/kinhin"),
            "/opt/homebrew/opt/kinhin-cli/bin/kinhin")
        XCTAssertEqual(
            Daemon.stableBinaryPath("/Users/a/.local/share/kinhin/versions/0.0.1-beta-10/kinhin"),
            "/Users/a/.local/share/kinhin/current/kinhin")
        let app = "/Applications/kinhin.app/Contents/Resources/bin/kinhin"
        XCTAssertEqual(Daemon.stableBinaryPath(app), app)
        let other = "/opt/homebrew/Cellar/other/1.0/bin/kinhin"
        XCTAssertEqual(Daemon.stableBinaryPath(other), other)
    }

    func testTheMismatchNoteNamesBothVersions() {
        XCTAssertNil(Daemon.versionMismatchNote(runningVersion: "1.0.0", current: "1.0.0"))
        let note = Daemon.versionMismatchNote(runningVersion: "1.0.0", current: "1.1.0")
        XCTAssertEqual(note, "the daemon runs 1.0.0, this kinhin is 1.1.0 — run `kinhin daemon restart`")
    }
}
