import KinhinKit
import XCTest

@testable import kinhin

/// `kinhin start` with a daemon up starts the daemon's fleet; it never runs, or waits on, a second engine.
final class StartCommandTests: XCTestCase {
    /// A daemon whose status changes to `afterStart` once it is told to start.
    private final class FakeDaemon: FleetServing, @unchecked Sendable {
        var calls: [String] = []
        var current: FleetStatus
        var afterStart: FleetStatus
        var startError: Error?
        var statusError: Error?

        init(_ current: FleetStatus, afterStart: FleetStatus = FleetStatus(running: true)) {
            self.current = current
            self.afterStart = afterStart
        }

        func status() async throws -> FleetStatus {
            if let statusError { throw statusError }
            return current
        }
        func start() async throws {
            calls.append("start")
            if let startError { throw startError }
            current = afterStart
        }
        func stop() async throws { calls.append("stop") }
        func setPaused(_ paused: Bool) async throws { calls.append(paused ? "pause" : "resume") }
        func deleteVM(id: String) async throws {}
        func pipelineDetail(vmID: String) async throws -> PipelineDetail? { nil }
        func pipelineLog(vmID: String, jobID: String, stepIndex: Int?) async throws -> PipelineLog? { nil }
        func rotate(_ target: CredentialRotation.Target, token: String) async throws {}
        func requeueQueuedJobs(for forge: ForgeID) async throws {}
        func skipQueuedJobs(for forge: ForgeID) async throws {}
        var logName: String { "fake daemon" }
    }

    private func failure(_ daemon: FakeDaemon) async -> RunCommands.ControlFailure? {
        do {
            let line = try await RunCommands.startFleet(on: daemon)
            XCTFail("expected a failure, got: \(line)")
        } catch let error as RunCommands.ControlFailure {
            return error
        } catch {
            XCTFail("unexpected \(error)")
        }
        return nil
    }

    func testAStoppedDaemonFleetIsStarted() async throws {
        let daemon = FakeDaemon(FleetStatus(running: false))
        let line = try await RunCommands.startFleet(on: daemon)
        XCTAssertEqual(daemon.calls, ["start"])
        XCTAssertEqual(line, "daemon fleet started (`kinhin stop` stops it)")
    }

    func testARunningDaemonFleetIsLeftAlone() async throws {
        let daemon = FakeDaemon(FleetStatus(running: true))
        let line = try await RunCommands.startFleet(on: daemon)
        XCTAssertEqual(daemon.calls, [])
        XCTAssertEqual(line, "the daemon's fleet is already running")
    }

    func testAPausedFleetSaysHowToResumeAndStaysPaused() async throws {
        var paused = FleetStatus(running: true)
        paused.paused = true
        let running = FakeDaemon(paused)
        let already = try await RunCommands.startFleet(on: running)
        XCTAssertEqual(running.calls, [])
        XCTAssertEqual(already, "the daemon's fleet is already running, but paused; `kinhin resume` lets it scale")

        let stopped = FakeDaemon(FleetStatus(running: false), afterStart: paused)
        let started = try await RunCommands.startFleet(on: stopped)
        XCTAssertEqual(stopped.calls, ["start"])
        XCTAssertEqual(started, "daemon fleet started, but paused; `kinhin resume` lets it scale")
    }

    /// The daemon answers ok to a start that did not work; only its status tells.
    func testAFleetThatDidNotStartIsAFailureWithItsReason() async {
        var failed = FleetStatus(running: false)
        failed.setAlert("startup", "github: 401 Bad credentials")
        failed.setAlert("queue:github", "newer, but not why it did not start")
        let error = await failure(FakeDaemon(FleetStatus(running: false), afterStart: failed))
        XCTAssertEqual(error?.message, "the fleet did not start: github: 401 Bad credentials")
        XCTAssertEqual(error?.exit, .runtime)
    }

    func testADaemonRefusalIsARuntimeFailureWithTheRawReason() async {
        let refusesStart = FakeDaemon(FleetStatus(running: false))
        refusesStart.startError = RPCError.rejected("no engine")
        let startError = await failure(refusesStart)
        XCTAssertEqual(startError?.message, "no engine")
        XCTAssertEqual(startError?.exit, .runtime)

        let refusesStatus = FakeDaemon(FleetStatus(running: false))
        refusesStatus.statusError = RPCError.rejected("no engine")
        let statusError = await failure(refusesStatus)
        XCTAssertEqual(statusError?.message, "no engine")
        XCTAssertEqual(refusesStatus.calls, [])
    }

    /// The foreground path uses the same rule, so it exits instead of waiting on an engine that never started.
    func testStartFailureIsNilOnlyForARunningFleet() {
        XCTAssertNil(RunCommands.startFailure(FleetStatus(running: true)))
        XCTAssertEqual(
            RunCommands.startFailure(FleetStatus(running: false))?.message,
            "the fleet did not start; `kinhin logs` may say why")
    }
}
