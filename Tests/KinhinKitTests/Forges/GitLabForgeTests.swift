import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The GitLab forge against a small simulated GitLab (runners, jobs) behind
/// `StubProtocol`: its mapping onto the Forge surface, and the engine driving
/// one instance through create → online → busy → self-delete → VM deleted.
final class GitLabForgeTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge(
        server: FakeGitLabServer, scope: GitLabScope = .project(id: 7, path: "acme/api"), labels: [String] = ["macos"],
        poolLabels: [String] = []
    ) -> GitLabForge {
        StubProtocol.handler = { server.handle($0) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GitLabClient(
            credentials: GitLabCredentials(token: "glpat", scope: "acme/api"),
            session: URLSession(configuration: config))
        return GitLabForge(
            credentials: .gitlab(token: "glpat", scope: "acme/api", instance: GitLabCredentials.defaultInstance),
            labels: labels, poolLabels: poolLabels, client: client, scope: scope, runnerListTTL: 0,
            jobCheckInterval: 0)
    }

    // MARK: - Forge surface

    func testIdentityAndBehavior() {
        let forge = makeForge(server: FakeGitLabServer())
        XCTAssertEqual(forge.id, .gitlab)
        XCTAssertEqual(forge.account, "gitlab")
        XCTAssertEqual(forge.registration, .perRunner)
        XCTAssertEqual(forge.exitSemantics, .deregisters)
        XCTAssertEqual(forge.registrationURL(), "https://gitlab.com")
        XCTAssertFalse(forge.attributesByRepo, "a project scope has nothing to break down")
        XCTAssertTrue(makeForge(server: FakeGitLabServer(), scope: .group(id: 3, path: "acme")).attributesByRepo)
    }

    func testRegistrationCreatesOneRunnerPerNameWithPoolTags() async throws {
        let server = FakeGitLabServer()
        let forge = makeForge(server: server)
        let tokens = try await forge.registrationTokens(
            runnerNames: ["kinhin-1-r1", "kinhin-1-r2"], labels: ["macos", "kinhin-host"])
        XCTAssertEqual(Set(tokens.keys), ["kinhin-1-r1", "kinhin-1-r2"])
        XCTAssertNotEqual(tokens["kinhin-1-r1"], tokens["kinhin-1-r2"], "each runner has its own token")
        XCTAssertEqual(server.createdTags, [["macos", "kinhin-host"], ["macos", "kinhin-host"]])

        // Just created, never contacted: listed (so cleanup finds them) but not online.
        let runners = try await forge.runners()
        XCTAssertEqual(runners.map(\.name).sorted(), ["kinhin-1-r1", "kinhin-1-r2"])
        XCTAssertTrue(runners.allSatisfy { !$0.online })
    }

    /// The pool's labels replace the account's: a Linux pool must not re-gain
    /// the account's `macos`/`arm64`, which routing deliberately removed.
    func testPoolLabelsReplaceAccountLabelsOnTheRunner() async throws {
        let server = FakeGitLabServer()
        let forge = makeForge(server: server, labels: ["self-hosted", "macos", "arm64"])
        _ = try await forge.registrationTokens(
            runnerNames: ["kinhin-1"], labels: ["self-hosted", "x64", "kinhin-docker"])
        XCTAssertEqual(server.createdTags, [["self-hosted", "x64", "kinhin-docker"]])
    }

    func testRegistrationFallsBackToAccountLabelsWithoutAPool() async throws {
        let server = FakeGitLabServer()
        let forge = makeForge(server: server, labels: ["self-hosted", "macos"])
        _ = try await forge.registrationTokens(runnerNames: ["kinhin-1"], labels: [])
        XCTAssertEqual(server.createdTags, [["self-hosted", "macos"]])
    }

    /// GitLab dispatches a job to a runner whose tags include every job tag, so
    /// demand is the jobs whose tags a pool can all satisfy.
    func testQueuedJobsNeedEveryJobTagServedByAPool() async throws {
        let server = FakeGitLabServer()
        server.pending = [
            (1, "build", ["macos"]),
            (2, "host-build", ["macos", "kinhin-host"]),
            (3, "linux", ["docker"]),
            (4, "untagged", []),
            (5, "subset", ["arm64"]),
            (6, "mixed", ["macos", "gpu"]),
            (7, "cased", ["MacOS"]),
        ]
        let forge = makeForge(
            server: server, labels: ["macos", "arm64"], poolLabels: ["macos", "arm64", "kinhin-host", "xcode"])
        let jobs = try await forge.queuedJobs()
        XCTAssertEqual(jobs.map(\.name), ["build", "host-build", "subset", "cased"])
        XCTAssertEqual(jobs[1].labels, ["macos", "kinhin-host"], "tags route the job to a pool")
        XCTAssertEqual(jobs.first?.repository, "acme/api")
    }

    func testMergeRequestJobsAreForkJobs() async throws {
        let server = FakeGitLabServer()
        server.pending = [(1, "build", ["macos"])]
        server.mergeRequestJobIDs = [1]
        let forge = makeForge(server: server)
        let queued = try await forge.queuedJobs()
        XCTAssertEqual(queued.map(\.isFork), [true], "an MR ref may carry a fork's code")
        server.pending = []
        server.running = [(2, "test", ["macos"], "kinhin-1")]
        server.mergeRequestJobIDs = [2]
        let running = try await forge.runningJobs()
        XCTAssertEqual(running.map(\.isFork), [true])
    }

    func testReplacingPoolLabelsChangesDemandFilter() async throws {
        let server = FakeGitLabServer()
        server.pending = [(1, "build", ["macos"]), (2, "gpu", ["gpu"])]
        let forge = makeForge(server: server, poolLabels: ["macos"])
        let reloaded = forge.replacingPoolLabels(["macos", "gpu"])
        let before = try await forge.queuedJobs()
        let after = try await reloaded.queuedJobs()
        XCTAssertEqual(before.map(\.name), ["build"])
        XCTAssertEqual(after.map(\.name), ["build", "gpu"])
    }

    func testQueuedJobsFallBackToAccountLabelsWithoutPools() async throws {
        let server = FakeGitLabServer()
        server.pending = [(1, "build", ["macos"]), (2, "host-build", ["macos", "kinhin-host"])]
        let jobs = try await makeForge(server: server).queuedJobs()
        XCTAssertEqual(jobs.map(\.name), ["build"])
    }

    func testRunningJobsMarkTheirRunnersBusy() async throws {
        let server = FakeGitLabServer()
        let forge = makeForge(server: server)
        _ = try await forge.registrationTokens(runnerNames: ["kinhin-1"], labels: [])
        server.setStatus("kinhin-1", "online")
        server.running = [(9, "test", ["macos"], "kinhin-1")]

        let running = try await forge.runningJobs()
        XCTAssertEqual(running.first?.runnerName, "kinhin-1")
        let runner = try await forge.runners().first
        XCTAssertEqual(runner?.busy, true)
        XCTAssertEqual(runner?.online, true)
    }

    // MARK: - Single-job runners

    func testAStrictRunnerIsDeletedByIDOnceItsJobsAreFinished() async throws {
        let server = FakeGitLabServer()
        let forge = makeForge(server: server)
        _ = try await forge.registrationTokens(runnerNames: ["kinhin-1"], labels: [])
        server.setStatus("kinhin-1", "online")
        let runners = try await forge.runners()

        // No job yet, a running one, and one still cancelling (its `after_script` runs): all stay.
        for statuses in [[], ["running"], ["canceling"]] {
            server.runnerJobs = statuses
            let retired = await forge.retireSingleJobRunners(runners)
            XCTAssertEqual(retired, [], "\(statuses)")
        }
        XCTAssertEqual(server.runnerNames, ["kinhin-1"])
        let before = await forge.runnersReportedFinished(["kinhin-1"])
        XCTAssertEqual(before, [])

        server.runnerJobs = ["failed"]
        let retired = await forge.retireSingleJobRunners(runners)
        XCTAssertEqual(retired, Set(runners.map(\.id)))
        XCTAssertEqual(server.runnerNames, [], "deleted by id")
        let after = await forge.runnersReportedFinished(["kinhin-1", "kinhin-2"])
        XCTAssertEqual(after, ["kinhin-1"])
    }

    // MARK: - Engine round trip

    /// Unset isolation is `strict`: the runner's token is revoked before the job, so the runner stays registered.
    func testEngineDeletesAStrictRunnerAfterItsJob() async throws {
        let server = FakeGitLabServer()
        server.pending = [(1, "build", ["macos"])]
        let forge = makeForge(server: server)
        var config = try ConfigLoader.parse(
            """
            labels: [macos]
            accounts:
              - name: gitlab
                forge: gitlab
                scope: acme/api
            """, host: .macOS())
        config.pollInterval = 5
        config.vmBootTimeout = 30
        let tart = FakeTart()
        let ssh = FakeSSH()
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: tart, store: makeTestStore(), ssh: ssh, host: testHost)
        engine.forgeState.withLock { $0.byPlatform["gitlab"] = forge }

        try await engine.reconcileOnce()
        try await waitUntil { !ssh.scripts.isEmpty }
        let id = try XCTUnwrap(server.runnerNames.first)
        XCTAssertTrue(ssh.scripts.last?.contains("reset_authentication_token") == true)

        // A short job no poll sees running.
        server.pending = []
        server.runnerJobs = ["success"]
        server.setStatus(id, "online")
        try await waitUntil { await engine.status().records.isEmpty }
        XCTAssertEqual(server.runnerNames, [])
        XCTAssertTrue(tart.deleteCalls.contains(id))
    }

    func testEngineRunsAGitLabInstanceUntilItsRunnerDeletesItself() async throws {
        let server = FakeGitLabServer()
        server.pending = [(1, "build", ["macos"])]
        let forge = makeForge(server: server)
        let config = try ConfigLoader.parse(
            """
            labels: [macos]
            accounts:
              - name: gitlab
                forge: gitlab
                scope: acme/api
            """, host: .macOS())
        var cfg = config
        cfg.pollInterval = 5
        cfg.vmBootTimeout = 30
        let tart = FakeTart()
        let ssh = FakeSSH()
        let engine = FleetEngine(
            config: cfg, github: FakeGitHub(), tart: tart, store: makeTestStore(), ssh: ssh, host: testHost)
        engine.forgeState.withLock { $0.byPlatform["gitlab"] = forge }

        try await engine.reconcileOnce()
        try await waitUntil { server.runnerNames.count == 1 }
        let id = try XCTUnwrap(server.runnerNames.first)

        // The registration script starts run-single with the created runner's token.
        try await waitUntil { !ssh.scripts.isEmpty }
        let script = try XCTUnwrap(ssh.scripts.last)
        XCTAssertTrue(script.contains("run-single"), script)
        XCTAssertTrue(script.contains("glrt-\(id)"), "the runner's own token is written for the agent")

        // The agent connects and takes the job, then deletes its runner.
        server.setStatus(id, "online")
        server.pending = []
        server.running = [(1, "build", ["macos"], id)]
        _ = try await forge.runningJobs()
        try await waitUntil { await engine.status().records.first?.phase == .busy }

        server.running = []
        server.deleteRunner(named: id)
        try await waitUntil { await engine.status().records.isEmpty }
        XCTAssertTrue(tart.deleteCalls.contains(id), "the VM is deleted once its runner is gone")
    }

}

/// A minimal GitLab: runners created through `POST /user/runners`, listed
/// and deleted, plus scripted pending and running jobs for one project.
final class FakeGitLabServer: Sendable {
    private struct Runner: Sendable {
        let id: Int
        let name: String
        var status: String
    }

    private struct State: Sendable {
        var runners: [Runner] = []
        var nextID = 1
        var createdTags: [[String]] = []
        var pending: [(Int, String, [String])] = []
        var running: [(Int, String, [String], String)] = []
        var mergeRequestJobIDs: Set<Int> = []
        var runnerJobs: [String] = []
    }

    private let state = Mutex(State())

    var createdTags: [[String]] { state.withLock { $0.createdTags } }
    var runnerNames: [String] { state.withLock { $0.runners.map(\.name) } }
    var pending: [(Int, String, [String])] {
        get { state.withLock { $0.pending } }
        set { state.withLock { $0.pending = newValue } }
    }
    var running: [(Int, String, [String], String)] {
        get { state.withLock { $0.running } }
        set { state.withLock { $0.running = newValue } }
    }
    /// Jobs reported as belonging to a merge-request pipeline.
    var mergeRequestJobIDs: Set<Int> {
        get { state.withLock { $0.mergeRequestJobIDs } }
        set { state.withLock { $0.mergeRequestJobIDs = newValue } }
    }

    /// The statuses `GET /runners/:id/jobs` reports.
    var runnerJobs: [String] {
        get { state.withLock { $0.runnerJobs } }
        set { state.withLock { $0.runnerJobs = newValue } }
    }

    func setStatus(_ name: String, _ status: String) {
        state.withLock { state in
            if let index = state.runners.firstIndex(where: { $0.name == name }) { state.runners[index].status = status }
        }
    }

    func deleteRunner(named name: String) {
        state.withLock { $0.runners.removeAll { $0.name == name } }
    }

    func handle(_ request: URLRequest) -> (Int, Data, [String: String]) {
        let path = request.url?.path ?? ""
        let query = request.url?.query ?? ""
        switch (request.httpMethod ?? "GET", path) {
        case ("POST", "/api/v4/user/runners"):
            let json = (try? JSONSerialization.jsonObject(with: bodyData(request))) as? [String: Any] ?? [:]
            let name = json["description"] as? String ?? ""
            let id: Int = state.withLock { state in
                let id = state.nextID
                state.nextID += 1
                state.runners.append(Runner(id: id, name: name, status: "never_contacted"))
                state.createdTags.append(json["tag_list"] as? [String] ?? [])
                return id
            }
            return json201(#"{"id":\#(id),"token":"glrt-\#(name)"}"#)
        case ("GET", "/api/v4/projects/7/runners"):
            let body = state.withLock {
                $0.runners.map { #"{"id":\#($0.id),"description":"\#($0.name)","status":"\#($0.status)"}"# }
            }
            return (200, Data("[\(body.joined(separator: ","))]".utf8), [:])
        case ("GET", _) where path.hasPrefix("/api/v4/runners/") && path.hasSuffix("/jobs"):
            let rows = runnerJobs.map { #"{"status":"\#($0)"}"# }
            return (200, Data("[\(rows.joined(separator: ","))]".utf8), [:])
        case ("GET", "/api/v4/projects/7/jobs"):
            let rows: [String]
            let mergeRequests = mergeRequestJobIDs
            func pipeline(_ id: Int) -> String {
                mergeRequests.contains(id) ? #","pipeline":{"id":1,"source":"merge_request_event"}"# : ""
            }
            if query.contains("running") {
                rows = running.map { job in
                    #"{"id":\#(job.0),"name":"\#(job.1)","tag_list":\#(tags(job.2)),"runner":{"description":"\#(job.3)"}\#(pipeline(job.0))}"#
                }
            } else {
                rows = pending.map {
                    #"{"id":\#($0.0),"name":"\#($0.1)","tag_list":\#(tags($0.2))\#(pipeline($0.0))}"#
                }
            }
            return (200, Data("[\(rows.joined(separator: ","))]".utf8), [:])
        case ("DELETE", _) where path.hasPrefix("/api/v4/runners/"):
            let id = Int(path.split(separator: "/").last ?? "") ?? -1
            let removed = state.withLock { state -> Bool in
                guard state.runners.contains(where: { $0.id == id }) else { return false }
                state.runners.removeAll { $0.id == id }
                return true
            }
            // Like the real API: a runner that does not exist is a 404, not a
            // silent success (the client turns it into `ForgeAPIError`).
            return removed ? (204, Data(), [:]) : (404, Data("404 Not Found".utf8), [:])
        default:
            return (404, Data(), [:])
        }
    }

    private func json201(_ body: String) -> (Int, Data, [String: String]) { (201, Data(body.utf8), [:]) }

    private func tags(_ tags: [String]) -> String {
        "[" + tags.map { "\"\($0)\"" }.joined(separator: ",") + "]"
    }

    private func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

}
