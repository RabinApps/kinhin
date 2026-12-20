import AppKit
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

/// How a saved config edit reaches the daemon, and what the user is told when it doesn't. What the daemon then does
/// with it (live reload or engine rebuild) is covered by `ReloadConfigTests` and `DaemonRebuildTests`.
@MainActor
final class FleetControllerConfigPushTests: XCTestCase {
    private var dir: URL!
    private var url: URL!
    private var fleet: FleetController!
    private var daemon: FakeFleetServing!
    private var alerts: [(title: String, body: String)] = []

    override func setUp() async throws {
        try await super.setUp()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-cfgpush-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("config.yaml")
        try "labels: [a]\n".write(to: url, atomically: true, encoding: .utf8)
        daemon = FakeFleetServing()
        fleet = FleetController()
        fleet.environment.configURL = url
        fleet.environment.daemonProbe = { false }
        fleet.service = daemon
        alerts = []
        AlertKit.runModal = { [unowned self] alert in
            alerts.append((alert.messageText, alert.informativeText))
            return .alertFirstButtonReturn
        }
    }

    override func tearDown() async throws {
        AlertKit.runModal = { $0.runModal() }
        try? FileManager.default.removeItem(at: dir)
        fleet = nil
        try await super.tearDown()
    }

    private var pushProblem: String? { fleet.problems[.configPush] }

    private func waitUntil(_ message: String, _ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            if ContinuousClock.now > deadline { return XCTFail("timed out: \(message)") }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    func testAPushReloadsTheDaemonsConfig() async {
        await fleet.applyConfigToEngine()
        XCTAssertTrue(daemon.calls.contains("reloadConfig"))
        XCTAssertNil(pushProblem)
    }

    func testAFailedSaveFromTheWindowAlertsAndASuccessfulOneClearsTheProblem() async {
        fleet.configPush.delay = .milliseconds(10)
        daemon.commandError = RPCError.rejected("restart failed: tart is not installed")

        fleet.pushConfigToEngine()  // the window's save path
        await waitUntil("alerted") { alerts.count == 1 }
        XCTAssertEqual(alerts.first?.title, "Config change not applied")
        XCTAssertEqual(alerts.first?.body, pushProblem, "the alert and the status line say the same thing")
        XCTAssertTrue(pushProblem?.contains("tart is not installed") == true, pushProblem ?? "nil")

        daemon.commandError = nil
        fleet.pushConfigToEngine()
        await waitUntil("problem cleared") { pushProblem == nil }
        XCTAssertEqual(alerts.count, 1, "a push that applied says nothing more")
    }

    func testAFailedPushFromShortcutsStaysOnTheStatusLine() async {
        fleet.configPush.delay = .milliseconds(10)
        daemon.commandError = RPCError.timeout
        fleet.pushConfigToEngine(alertOnFailure: false)
        await waitUntil("flushed") { pushProblem != nil && !fleet.configPush.isScheduled }
        XCTAssertTrue(alerts.isEmpty, "no modal for an edit made from Shortcuts")
    }

    func testARefusalWhileSetupIsUnfinishedIsNotReported() async {
        fleet.setupIncomplete = true
        fleet.configPushAlertsOnFailure = true
        daemon.commandError = RPCError.rejected("reload failed")
        await fleet.applyConfigToEngine()
        XCTAssertNil(pushProblem)
        XCTAssertTrue(alerts.isEmpty)
    }

    func testDeadDaemonReloadFailureIsShownNotThrown() async {
        fleet.backend = .daemon(RPCClient(socketURL: dir.appendingPathComponent("no-daemon.sock")))
        await fleet.applyConfigToEngine()
        XCTAssertNil(fleet.status, "the unreachable daemon reads as no status afterwards")
        XCTAssertTrue(pushProblem?.contains("could not connect to daemon") == true, pushProblem ?? "nil")
    }

    func testNoBackendIsANoOp() async {
        fleet.service = nil
        await fleet.applyConfigToEngine()
        XCTAssertNil(fleet.service)
        XCTAssertNil(pushProblem)
    }

    // MARK: - Auto-resume policy

    func testAutoResumePolicyWritesTheConfigAndPushesIt() async throws {
        var flushes = 0
        fleet.configPush.delay = .milliseconds(10)
        fleet.configPush.flush = { flushes += 1 }

        try await fleet.setAutoResumePolicy(true)

        XCTAssertEqual(try ConfigStore.snapshot(at: url)?.autoResume, true)
        let deadline = ContinuousClock.now + .seconds(5)
        while flushes == 0, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(flushes, 1, "the edit reaches the engine")
    }

    func testAutoResumePolicyThrowsWhenTheConfigIsMissingAndPushesNothing() async {
        try? FileManager.default.removeItem(at: url)
        var flushes = 0
        fleet.configPush.delay = .milliseconds(10)
        fleet.configPush.flush = { flushes += 1 }
        do {
            try await fleet.setAutoResumePolicy(true)
            XCTFail("a missing config must fail the intent")
        } catch {
            try? await Task.sleep(for: .milliseconds(80))
            XCTAssertEqual(flushes, 0, "nothing was written, so nothing is pushed")
        }
    }
}
