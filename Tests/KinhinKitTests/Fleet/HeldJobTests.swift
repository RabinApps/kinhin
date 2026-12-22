import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A `strict` Azure DevOps job is let go only once Azure confirms that its agent is disabled.
final class HeldJobTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private struct Server {
        /// Whether the PATCH that disables the agent takes effect.
        var obeys = true
        var patchStatus = 200
        var enabled = true
        var listed = true
        var finishedOne = false
        var busy = true
        /// Azure has reserved a job for the agent, which the agent list does not show yet.
        var reserved = false
        var writes: [String] = []
    }

    private func serve(_ server: Server) -> Locked<Server> {
        let state = Locked(server)
        StubProtocol.handler = { request in
            let method = request.httpMethod ?? "GET"
            return state.withLock { state in
                if method != "GET" {
                    state.writes.append(method)
                    if method == "DELETE", state.reserved { return (400, Data("{}".utf8), [:]) }
                    guard state.patchStatus == 200 else { return (state.patchStatus, Data("{}".utf8), [:]) }
                    if method == "PATCH", state.obeys { state.enabled = false }
                    if method == "DELETE" { state.listed = false }
                    return (200, Data("{}".utf8), [:])
                }
                let last = state.finishedOne ? #","lastCompletedRequest":{"requestId":4}"# : ""
                let job = state.busy ? #","assignedRequest":{"requestId":5}"# : ""
                let agent =
                    #"{"id":7,"name":"kinhin-1","status":"online","enabled":\#(state.enabled)\#(job)\#(last)}"#
                return (200, Data("{\"count\":1,\"value\":[\(state.listed ? agent : "")]}".utf8), [:])
            }
        }
        return state
    }

    private func makeForge() -> AzureDevOpsForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let credentials = AzureDevOpsCredentials(token: "pat", scope: "Pool", instance: "https://dev.azure.com/acme")
        return AzureDevOpsForge(
            credentials: ForgeCredentials(
                forge: .azuredevops, token: "pat", scope: "Pool", instance: "https://dev.azure.com/acme"),
            labels: ["kinhin"],
            client: AzureDevOpsClient(credentials: credentials, session: URLSession(configuration: config)),
            pool: AzureDevOpsPool(id: 12, name: "Pool"), account: "ado", listTTL: 0)
    }

    /// An engine watching one instance, with the SSH that records what runs in it.
    private func makeEngine(isolation: IsolationMode = .strict) async throws
        -> (engine: FleetEngine, ssh: FakeSSH)
    {
        var config = makeTestConfig()
        config.isolation = isolation
        let ssh = FakeSSH()
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: ssh, host: testHost,
            dependencies: .init(
                tokenLoader: { _, _ in "t" }, exitWatchInterval: .milliseconds(20),
                watchdog: Watchdog(livenessInterval: .seconds(3600), idleGrace: .milliseconds(100)),
                runnerCacheTTL: .zero))
        var record = VMRecord(id: "kinhin-1", phase: .ready)
        record.runtimeID = .tart
        record.isolation = isolation.rawValue
        record.ip = "10.0.0.2"
        engine.store.upsert(record)
        return (engine, ssh)
    }

    private func releases(_ ssh: FakeSSH) -> Int {
        ssh.scripts.filter { $0.contains(RunnerBootstrap.azureHoldDirectory) }.count
    }

    private func watch(_ engine: FleetEngine) -> Task<Void, Error> {
        let forge = makeForge()
        let task = Task { try await engine.awaitRunnerExit(id: "kinhin-1", forge: forge) }
        addTeardownBlock { task.cancel() }
        return task
    }

    func testTheJobIsReleasedOnceAfterItsAgentIsDisabled() async throws {
        let server = serve(Server())
        let (engine, ssh) = try await makeEngine()
        _ = watch(engine)

        try await waitUntil(timeout: 10) { self.releases(ssh) > 0 }
        XCTAssertFalse(server.withLock { $0.enabled })
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(releases(ssh), 1)
        XCTAssertEqual(engine.store.all.map(\.phase), [.busy], "the instance stays for its job")
    }

    /// After a daemon restart the agent is already disabled; its job may still be waiting.
    func testAnAdoptedInstanceIsReleased() async throws {
        _ = serve(Server(enabled: false))
        let (engine, ssh) = try await makeEngine()
        _ = watch(engine)
        try await waitUntil(timeout: 10) { self.releases(ssh) > 0 }
    }

    func testAJobStaysHeldWhileTheAgentIsNotConfirmedDisabled() async throws {
        for server in [Server(obeys: false), Server(patchStatus: 500)] {
            let state = serve(server)
            let (engine, ssh) = try await makeEngine()
            let task = watch(engine)
            try await waitUntil(timeout: 10) { state.withLock { $0.writes.count } > 2 }
            XCTAssertEqual(releases(ssh), 0)
            XCTAssertEqual(engine.store.all.count, 1)
            task.cancel()
            _ = try? await task.value  // cancelled on purpose
        }
    }

    func testAnAgentThatDoesNotHoldItsJobCostsTheInstance() async throws {
        _ = serve(Server())
        let (engine, ssh) = try await makeEngine()
        ssh.failWith = "not held"
        ssh.failureExitCode = RunnerBootstrap.azureNotHeldExit
        _ = watch(engine)
        try await waitUntil(timeout: 10) { engine.store.all.isEmpty }
    }

    /// Seen live: the job was reserved, so it was no demand, and its agent still looked idle.
    func testAnAgentWithAReservedJobIsNotScaledDown() async throws {
        for reserved in [true, false] {
            let server = serve(Server(busy: false, reserved: reserved))
            let (engine, _) = try await makeEngine()
            engine.forgeState.withLock { $0.byPlatform["ado"] = makeForge() }
            engine.store.update(id: "kinhin-1") { $0.platform = "ado" }
            let closed = await engine.closeIdleForScaleDown("kinhin-1")
            XCTAssertEqual(closed, !reserved)
            XCTAssertEqual(server.withLock { $0.writes }, ["DELETE"])
            XCTAssertEqual(server.withLock { $0.listed }, reserved)
        }
    }

    func testASecondJobIsNeverReleased() async throws {
        _ = serve(Server(finishedOne: true))
        let (engine, ssh) = try await makeEngine()
        _ = watch(engine)
        try await waitUntil(timeout: 10) { engine.store.all.isEmpty }
        XCTAssertEqual(releases(ssh), 0)
    }

    func testASharedInstanceIsNotTouched() async throws {
        let server = serve(Server())
        let (engine, ssh) = try await makeEngine(isolation: .shared)
        _ = watch(engine)
        try await waitUntil(timeout: 10) { engine.store.all.first?.phase == .busy }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(releases(ssh), 0)
        XCTAssertEqual(server.withLock { $0.writes }, [])
    }
}
