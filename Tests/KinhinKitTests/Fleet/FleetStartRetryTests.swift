import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A fleet that could not start because no forge answered keeps trying, until it runs or is stopped.
final class FleetStartRetryTests: XCTestCase {
    private let limited = GitHubError.rateLimited(resetAt: Date(timeIntervalSince1970: 2_000_000_000))

    private func makeEngine(_ github: FakeGitHub, claimHost: (@Sendable () throws -> Void)? = nil) -> FleetEngine {
        var dependencies = FleetEngine.Dependencies(tokenLoader: { _, _ in "test-token" })
        dependencies.claimHost = claimHost
        return FleetEngine(
            config: makeTestConfig(), github: github, tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: dependencies)
    }

    private func isRetrying(_ engine: FleetEngine) -> Bool { engine.startRetry.withLock { $0 != nil } }

    private func waitUntil(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition(), what)
    }

    /// The quota ran out before the queue could be read, as it does when a restart meets a spent budget.
    func testAFleetTheRateLimitKeptDownStartsOnceItLifts() async throws {
        let github = FakeGitHub()
        github.runningJobsError = limited
        let engine = makeEngine(github)
        await engine.start()
        XCTAssertFalse(engine.running)
        XCTAssertTrue(isRetrying(engine))

        let stillLimited = await engine.retryStart()
        XCTAssertFalse(stillLimited, "another attempt is due")
        XCTAssertFalse(engine.running)

        github.runningJobsError = nil
        let lifted = await engine.retryStart()
        XCTAssertTrue(lifted)
        XCTAssertTrue(engine.running)
        XCTAssertNotNil(engine.reconcileTask, "it must reconcile, not only say that it runs")
        let error = await engine.status().lastError
        XCTAssertNil(error)
        await engine.stop()
    }

    func testTheScheduledAttemptStartsTheFleetByItself() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(github)
        engine.scheduleStartRetry(after: .milliseconds(1))
        try await waitUntil("the fleet starts") { engine.running && engine.reconcileTask != nil }
        try await waitUntil("nothing is left to retry") { !self.isRetrying(engine) }
        await engine.stop()
    }

    func testAStopEndsTheAttempts() async throws {
        let github = FakeGitHub()
        github.runningJobsError = limited
        let engine = makeEngine(github)
        await engine.start()
        await engine.stop()
        XCTAssertFalse(isRetrying(engine))

        github.runningJobsError = nil
        let done = await engine.retryStart()
        XCTAssertTrue(done, "an attempt that was already due gives up")
        XCTAssertFalse(engine.running, "a fleet the user stopped stays stopped")
        engine.scheduleStartRetry(after: .zero)
        XCTAssertFalse(isRetrying(engine))
    }

    func testAnEngineTheHostLockRefusedDoesNotRetry() async throws {
        let engine = makeEngine(FakeGitHub(), claimHost: { throw Daemon.DaemonError.alreadyRunning })
        await engine.start()
        XCTAssertFalse(isRetrying(engine), "it would take the host over when the owner restarts")
    }

    func testAReloadGoesOnTrying() async throws {
        let github = FakeGitHub()
        github.runningJobsError = limited
        let old = makeEngine(github)
        await old.start()
        let replacement = makeEngine(FakeGitHub())
        let result = await old.handOver(to: replacement)
        XCTAssertEqual(result, .handedOver(wasRunning: false, wasPaused: false))
        XCTAssertFalse(isRetrying(old), "two engines must not both start")
        try await waitUntil("the replacement starts") { replacement.running && replacement.reconcileTask != nil }
        XCTAssertFalse(old.running)
        await replacement.stop()
    }

    func testAReloadOfAStoppedFleetStartsNothing() async throws {
        let github = FakeGitHub()
        github.runningJobsError = limited
        let old = makeEngine(github)
        await old.start()
        await old.stop()
        let replacement = makeEngine(FakeGitHub())
        _ = await old.handOver(to: replacement)
        XCTAssertFalse(isRetrying(replacement))
        XCTAssertFalse(replacement.running)
    }
}
