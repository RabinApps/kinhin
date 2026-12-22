import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A Bitbucket runner is replaced once it has worked, and stays while it has only waited.
final class BitbucketGuestJobsTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private static let waiting = """
        [2026-12-19 21:27:25,959] Runner starting.
        [2026-12-19 21:27:27,307] Updating runner state to "ONLINE".
        """
    /// As runner 6.0.8 wrote it.
    private static let worked =
        waiting + """

            [2026-12-19 21:27:31,260] Setting runner state to executing step.
            [2026-12-19 21:27:31,271] Executing step. StepId{accountUuid={1}, stepUuid={2}}
            [2026-12-19 21:27:33,769] Executing build script in native script.
            [2026-12-19 21:28:34,663] Completing step with result Result{status=PASSED, error=None}.
            [2026-12-19 21:28:34,844] Finished executing step. StepId{accountUuid={1}, stepUuid={2}}
            """

    private func makeForge() -> BitbucketForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let credentials = BitbucketCredentials(token: "t", scope: "acme/widget")
        return BitbucketForge(
            credentials: ForgeCredentials(forge: .bitbucket, token: "t", scope: "acme/widget"), labels: ["kinhin"],
            client: BitbucketClient(credentials: credentials, session: URLSession(configuration: config)),
            scope: BitbucketScope(credentials: credentials), workspaceUUID: "{ws}", repositoryUUID: "{repo}",
            account: "bb", listTTL: 0)
    }

    /// Runs the real script in a home that holds `log`, and reads its output back.
    private func read(_ log: String?, runner: String = "kinhin-1") throws -> GuestJobs? {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("bb-jobs-\(UUID().uuidString)")
        let directory = home.appendingPathComponent("bitbucket-runners/\(runner)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }  // best effort: a temporary directory
        if let log {
            try log.write(to: directory.appendingPathComponent("runner.log"), atomically: true, encoding: .utf8)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", makeForge().guestJobsScript(runners: [runner])]
        process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin", "TZ": "UTC"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        return makeForge().guestJobs(from: String(decoding: data, as: UTF8.self))
    }

    func testTheRunnersLogSaysWhetherItWorked() throws {
        XCTAssertEqual(try read(Self.waiting), GuestJobs(ranJob: false))
        XCTAssertNil(try read(nil), "no log says nothing either way")

        let jobs = try XCTUnwrap(try read(Self.worked))
        XCTAssertTrue(jobs.ranJob)
        let outcome = try XCTUnwrap(jobs.lastOutcome)
        XCTAssertEqual(outcome.result, .success)
        let start = try XCTUnwrap(outcome.startedAt)
        XCTAssertEqual(start.timeIntervalSince1970, 1_797_715_651.271, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(outcome.completedAt).timeIntervalSince(start), 63.573, accuracy: 0.01)
    }

    func testResultsAndUnfinishedSteps() throws {
        for (status, result) in [("FAILED", JobOutcome.Result.failure), ("STOPPED", .cancellation), ("NEW", nil)]
            as [(String, JobOutcome.Result?)]
        {
            let log = Self.worked.replacingOccurrences(of: "PASSED", with: status)
            XCTAssertEqual(try XCTUnwrap(try read(log)).lastOutcome?.result, result, status)
        }
        let started = try XCTUnwrap(Self.worked.range(of: "\n[2026-12-19 21:28:34,663]"))
        XCTAssertEqual(try read(String(Self.worked[..<started.lowerBound])), GuestJobs(ranJob: true))
    }

    // MARK: - The engine

    private func watchIdleRunner(log: String, minRunners: Int, maxRunners: Int = 1, online: [String] = ["kinhin-1"])
        async throws
        -> (engine: FleetEngine, ssh: FakeSSH)
    {
        StubProtocol.handler = { request in
            let runners = request.url?.path.contains("pipelines-config/runners") == true
            let listed = online.map {
                #"{"uuid":"{\#($0)}","name":"\#($0)","labels":[],"state":{"status":"ONLINE"}}"#
            }
            return (200, Data(#"{"values":[\#(runners ? listed.joined(separator: ",") : "")]}"#.utf8), [:])
        }
        var config = makeTestConfig()
        config.isolation = .shared
        config.minRunners = minRunners
        config.maxRunners = maxRunners
        let ssh = FakeSSH()
        for call in 0..<50 { ssh.setStdout("+0000\nKINHIN-RUNNER-LOG\n\(log)", forCall: call) }
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: ssh, host: testHost,
            dependencies: .init(
                tokenLoader: { _, _ in "t" }, exitWatchInterval: .milliseconds(20),
                watchdog: Watchdog(livenessInterval: .seconds(3600), idleGrace: .milliseconds(100)),
                runnerCacheTTL: .zero))
        var record = VMRecord(id: "kinhin-1", phase: .ready)
        record.runtimeID = .tart
        record.isolation = IsolationMode.shared.rawValue
        record.ip = "10.0.0.2"
        record.platform = "bb"
        engine.store.upsert(record)
        let forge = makeForge()
        let task = Task { try await engine.awaitRunnerExit(id: "kinhin-1", forge: forge) }
        addTeardownBlock { task.cancel() }
        return (engine, ssh)
    }

    func testAnUnusedRunnerTheFloorNeedsStays() async throws {
        let (engine, ssh) = try await watchIdleRunner(log: Self.waiting, minRunners: 1)
        try await waitUntil(timeout: 10) { ssh.scripts.count >= 3 }
        XCTAssertEqual(engine.store.all.map(\.phase), [.ready])
    }

    func testAnUnusedRunnerNothingNeedsGoes() async throws {
        let (engine, _) = try await watchIdleRunner(log: Self.waiting, minRunners: 0)
        try await waitUntil(timeout: 10) { engine.store.all.isEmpty }
    }

    func testWithNoRoomForAReplacementTheWorkedRunnerGoesFirst() async throws {
        let (engine, _) = try await watchIdleRunner(log: Self.worked, minRunners: 1)
        try await waitUntil(timeout: 10) { engine.store.all.isEmpty }
    }

    /// With room, the runner that worked stays online until its replacement is, and the plan asks for that one.
    func testARunnerThatWorkedStaysUntilItsReplacementIsOnline() async throws {
        let (engine, ssh) = try await watchIdleRunner(
            log: Self.worked, minRunners: 1, maxRunners: 2, online: ["kinhin-1", "kinhin-2"])
        try await waitUntil(timeout: 10) { engine.store.all.first?.retiring == true }
        let scripts = ssh.scripts.count
        try await waitUntil(timeout: 10) { ssh.scripts.count >= scripts + 3 }
        XCTAssertEqual(engine.store.all.map(\.id), ["kinhin-1"], "no replacement yet")

        var replacement = VMRecord(id: "kinhin-2", phase: .ready)
        replacement.runtimeID = .tart
        replacement.platform = "bb"
        engine.store.upsert(replacement)
        try await waitUntil(timeout: 10) { engine.store.all.map(\.id) == ["kinhin-2"] }
    }

    func testAWorkedRunnerWaitsWhileItsReplacementIsStillOffline() async throws {
        let (engine, ssh) = try await watchIdleRunner(log: Self.worked, minRunners: 1, maxRunners: 2)
        var replacement = VMRecord(id: "kinhin-2", phase: .booting)
        replacement.runtimeID = .tart
        replacement.platform = "bb"
        engine.store.upsert(replacement)
        try await waitUntil(timeout: 10) { ssh.scripts.count >= 4 }
        XCTAssertEqual(Set(engine.store.all.map(\.id)), ["kinhin-1", "kinhin-2"])
    }

    func testAWorkedRunnerNoFloorNeedsGoesAtOnce() async throws {
        let (engine, _) = try await watchIdleRunner(log: Self.worked, minRunners: 0, maxRunners: 2)
        try await waitUntil(timeout: 10) { engine.store.all.isEmpty }
    }

    /// The old behaviour: a guest that cannot be read must not hold its slot for good.
    func testAnUnreadableLogCountsAsFinished() async throws {
        let (engine, ssh) = try await watchIdleRunner(log: Self.waiting, minRunners: 1)
        ssh.failWith = "no route"
        for call in 0..<50 { ssh.setStdout("", forCall: call) }
        try await waitUntil(timeout: 10) { engine.store.all.isEmpty }
    }
}
