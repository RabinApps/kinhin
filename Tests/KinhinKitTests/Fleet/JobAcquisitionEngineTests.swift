import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A `strict` Buildkite instance registers with one job's token, and waits, idle, while there is no job to take.
final class JobAcquisitionEngineTests: XCTestCase {
    private var engines: [FleetEngine] = []

    /// An instance left behind keeps asking for jobs, and the stub handler is shared with the tests that follow.
    override func tearDown() async throws {
        for engine in engines { await engine.stop() }
        engines = []
        StubProtocol.handler = nil
        try await super.tearDown()
    }

    private let id = BuildkiteStacksStub.id

    private func makeEngine(_ api: BuildkiteStacksStub, ssh: FakeSSH, minRunners: Int = 0) -> FleetEngine {
        var config = makeTestConfig()
        config.isolation = nil  // strict
        config.accounts = [.init(name: "buildkite", forge: .buildkite, scope: "acme/default")]
        config.minRunners = minRunners
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: ssh, host: testHost,
            dependencies: .init(
                tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20), runnerCacheTTL: .zero))
        let forge = api.forge(session: api.session())
        engine.forgeState.withLock { $0.byPlatform["buildkite"] = forge }
        engines.append(engine)
        return engine
    }

    private func registration(_ ssh: FakeSSH) -> String? {
        ssh.scripts.first { $0.contains("BUILDKITE_AGENT_TOKEN") }
    }

    func testAStrictRunnerRegistersForTheWaitingJobAndNeverSeesTheClusterToken() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1))]
        let ssh = FakeSSH()
        let engine = makeEngine(api, ssh: ssh)

        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { self.registration(ssh) != nil }

        let script = try XCTUnwrap(registration(ssh))
        XCTAssertTrue(script.contains("bkjat_\(id(1))"), script)
        XCTAssertTrue(script.contains("'\(id(1))'"), script)
        XCTAssertTrue(script.contains("BUILDKITE_AGENT_ACQUIRE_JOB"), script)
        XCTAssertFalse(ssh.scripts.contains { $0.contains("bkct-cluster") })
    }

    func testWithNoJobTheInstanceWaitsAsAnIdleRunnerAndTakesTheNextOne() async throws {
        let api = BuildkiteStacksStub()
        let ssh = FakeSSH()
        let engine = makeEngine(api, ssh: ssh, minRunners: 1)

        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .ready }
        var records = await engine.status().records
        XCTAssertEqual(records.first?.awaitingJob, true)
        XCTAssertNil(registration(ssh))

        api.jobs = [.init(id: id(7))]
        try await waitUntil(timeout: 10) { self.registration(ssh) != nil }
        records = await engine.status().records
        XCTAssertNil(records.first?.awaitingJob)
        XCTAssertTrue(try XCTUnwrap(registration(ssh)).contains("bkjat_\(id(7))"))
    }

    func testJobsThatCannotBeTakenRaiseAnAlertUntilTheyCan() async throws {
        let api = BuildkiteStacksStub()
        api.failing = true
        let engine = makeEngine(api, ssh: FakeSSH(), minRunners: 1)
        @Sendable func alerted() async -> Bool {
            await engine.status().alerts?.contains {
                $0.source.hasPrefix("queue:claim:") && AlertEventKind.of(source: $0.source) == .queue
            } == true
        }

        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await alerted() }

        api.failing = false
        try await waitUntil(timeout: 20) { await !alerted() }
    }

    /// The job was taken elsewhere or cancelled while the instance booted: the idle instance is surplus.
    func testAWaitingInstanceNothingWantsIsScaledDown() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1))]
        api.notReserved = [id(1)]
        let engine = makeEngine(api, ssh: FakeSSH())

        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .ready }
        api.jobs = []
        try await engine.reconcileOnce()

        try await waitUntil(timeout: 10) { await engine.status().records.isEmpty }
    }
}
