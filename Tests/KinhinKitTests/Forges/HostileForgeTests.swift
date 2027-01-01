import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A forge server that lies: absurd totals, endless pages, repository names that try to steer the request path.
/// The clients must stay bounded and never request a path the server chose.
final class HostileForgeTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private static let token = "hostile-forge-tests"

    /// Counts the requests of this class and returns how many there were. The handler is shared by the whole test process, so
    /// what an earlier test left running can ask it too.
    private static func count(_ request: URLRequest, in requests: Locked<Int>) -> Int {
        requests.withLock {
            if request.value(forHTTPHeaderField: "Authorization")?.contains(token) == true { $0 += 1 }
            return $0
        }
    }

    private var session: URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }

    private func github(scope: String) -> GitHubClient {
        GitHubClient(credentials: GitHubCredentials(token: Self.token, scope: scope), session: session)
    }

    private func gitea(scope: String = "acme/api") -> GiteaClient {
        GiteaClient(
            credentials: GiteaCredentials(token: Self.token, scope: scope, instance: "https://gitea.example.com"),
            session: session)
    }

    private static func run(_ id: Int) -> String { "{\"id\":\(id),\"head_branch\":\"main\",\"head_sha\":\"abc\"}" }

    // MARK: - Hostile totals

    func testRunsSurviveAnyServerTotal() async throws {
        for total in [Int.max, Int.max - 50, Int.min, -5, 0] {
            let requests = Locked<Int>(0)
            StubProtocol.handler = { request in
                let n = Self.count(request, in: requests)
                return (
                    200, Data("{\"total_count\":\(total),\"workflow_runs\":[\(HostileForgeTests.run(n))]}".utf8), [:]
                )
            }
            let runs = try await github(scope: "acme/widgets").fetchRuns(status: "queued")
            XCTAssertGreaterThanOrEqual(runs.count, 1, "total \(total)")
            XCTAssertLessThanOrEqual(requests.withLock { $0 }, ForgePagination.maxPages, "total \(total)")
        }
    }

    func testRunnersSurviveAnyServerTotal() async throws {
        for total in [Int.max, Int.min, -5] {
            let requests = Locked<Int>(0)
            StubProtocol.handler = { request in
                let n = Self.count(request, in: requests)
                return (
                    200,
                    Data(
                        "{\"total_count\":\(total),\"runners\":[{\"id\":\(n),\"name\":\"r\(n)\",\"status\":\"online\",\"busy\":false}]}"
                            .utf8), [:]
                )
            }
            _ = try await github(scope: "acme/widgets").fetchRunners()
            XCTAssertLessThanOrEqual(requests.withLock { $0 }, ForgePagination.maxPages, "total \(total)")
        }
    }

    func testGiteaCountOnlyTotalDoesNotBuildAHugeArray() async throws {
        StubProtocol.handler = { _ in (200, Data("{\"total_count\":5000000}".utf8), [:]) }
        let tasks = try await gitea().queuedTasks()
        XCTAssertLessThanOrEqual(tasks.count, ForgePagination.maxReportedCount)
    }

    func testGiteaQueuedTaskCountIsClamped() async throws {
        for total in [Int.max, Int.min, -5] {
            StubProtocol.handler = { _ in (200, Data("{\"total_count\":\(total),\"entries\":[]}".utf8), [:]) }
            let count = try await gitea().queuedTaskCount()
            XCTAssertTrue((0...ForgePagination.maxReportedCount).contains(count), "total \(total) gave \(count)")
        }
    }

    // MARK: - Endless pages

    func testRunsStopAtThePageCapWhenEveryPageIsFull() async throws {
        let requests = Locked<Int>(0)
        StubProtocol.handler = { request in
            let n = Self.count(request, in: requests)
            let items = (0..<100).map { HostileForgeTests.run(n * 1000 + $0) }.joined(separator: ",")
            return (200, Data("{\"total_count\":1000000,\"workflow_runs\":[\(items)]}".utf8), [:])
        }
        _ = try await github(scope: "acme/widgets").fetchRuns(status: "queued")
        XCTAssertEqual(requests.withLock { $0 }, ForgePagination.maxPages)
    }

    func testRepositoryListStopsAtThePageCapWhenEveryPageIsFull() async throws {
        let requests = Locked<Int>(0)
        StubProtocol.handler = { request in
            let n = Self.count(request, in: requests)
            let items = (0..<100).map { "{\"full_name\":\"acme/r\(n)-\($0)\",\"private\":false}" }
            return (200, Data("[\(items.joined(separator: ","))]".utf8), [:])
        }
        _ = try await github(scope: "acme").listRepositories()
        XCTAssertEqual(requests.withLock { $0 }, ForgePagination.maxPages)
    }

    func testScopeRepositoryNamesStopAtThePageCapWhenEveryPageIsFull() async throws {
        let requests = Locked<Int>(0)
        StubProtocol.handler = { request in
            let n = Self.count(request, in: requests)
            let items = (0..<100).map { "{\"full_name\":\"acme/r\(n)-\($0)\"}" }
            return (200, Data("[\(items.joined(separator: ","))]".utf8), [:])
        }
        let names = try await github(scope: "acme").pagedRepoNames(path: "/orgs/acme/repos")
        XCTAssertEqual(requests.withLock { $0 }, ForgePagination.maxPages)
        XCTAssertLessThanOrEqual(names.count, ForgePagination.maxPages * 100)
    }

    func testGiteaRepositoryListStopsAtThePageCapWhenEveryPageIsFull() async throws {
        let requests = Locked<Int>(0)
        StubProtocol.handler = { request in
            let n = Self.count(request, in: requests)
            let items = (0..<50).map { "{\"full_name\":\"acme/r\(n)-\($0)\",\"private\":false}" }
            return (200, Data("{\"ok\":true,\"data\":[\(items.joined(separator: ","))]}".utf8), [:])
        }
        _ = try await gitea().listRepositories()
        XCTAssertEqual(requests.withLock { $0 }, ForgePagination.maxPages)
    }

    func testRunnerListStopsAtThePageCapWhenEveryPageIsFull() async throws {
        let requests = Locked<Int>(0)
        StubProtocol.handler = { request in
            let n = Self.count(request, in: requests)
            let items = (0..<100).map {
                "{\"id\":\(n * 1000 + $0),\"name\":\"r\",\"status\":\"online\",\"busy\":false}"
            }
            return (200, Data("{\"total_count\":1000000,\"runners\":[\(items.joined(separator: ","))]}".utf8), [:])
        }
        _ = try await github(scope: "acme/widgets").fetchRunners()
        XCTAssertEqual(requests.withLock { $0 }, ForgePagination.maxPages)
    }

    // MARK: - Hostile repository names

    private static let hostileNames = [
        "acme/../../user", "acme/x?y", "acme/x#y", "acme/%2e%2e/x", "acme/ok\nbad", "acme/a/b", "acme/", "acme/..",
    ]

    private func assertOnlyTheGoodRepositoryIsRead(
        listing: @escaping @Sendable (URLRequest) -> (Int, Data, [String: String])
    ) async throws {
        let paths = Locked<[String]>([])
        StubProtocol.handler = { request in
            let url = request.url!.absoluteString
            paths.withLock { $0.append(url) }
            if url.contains("/actions/runs") {
                return (200, Data("{\"total_count\":1,\"workflow_runs\":[\(HostileForgeTests.run(1))]}".utf8), [:])
            }
            return listing(request)
        }
        let runs = try await github(scope: "acme").fetchRuns(status: "queued")
        let runPaths = paths.withLock { $0 }.filter { $0.contains("/actions/runs") }
        XCTAssertEqual(runs.count, 1)
        XCTAssertEqual(runPaths.count, 1, "only the good repository is read: \(runPaths)")
        XCTAssertTrue(runPaths.allSatisfy { $0.contains("/repos/acme/good/actions/runs") }, "\(runPaths)")
    }

    func testHostileFullNamesFromTheOrgRepoListAreSkipped() async throws {
        let names = (Self.hostileNames + ["acme/good"]).map { "{\"full_name\":\(Self.json($0))}" }
        try await assertOnlyTheGoodRepositoryIsRead { _ in (200, Data("[\(names.joined(separator: ","))]".utf8), [:]) }
    }

    func testHostileFullNamesFromTheUserRepoFallbackAreSkipped() async throws {
        let names = (Self.hostileNames + ["acme/good"]).map { "{\"full_name\":\(Self.json($0))}" }
        try await assertOnlyTheGoodRepositoryIsRead { request in
            if request.url!.path.hasPrefix("/orgs/") { return (404, Data("{}".utf8), [:]) }
            return (200, Data("[\(names.joined(separator: ","))]".utf8), [:])
        }
    }

    func testFetchJobsRefusesAHostileRepositoryFromARunPayload() async {
        StubProtocol.handler = { request in
            XCTFail("no request may be sent for \(request.url!)")
            return (200, Data("{\"jobs\":[]}".utf8), [:])
        }
        for name in Self.hostileNames {
            do {
                _ = try await github(scope: "acme").fetchJobs(runID: 1, repository: name)
                XCTFail("expected an error for \(name)")
            } catch {}
        }
    }

    private static func json(_ string: String) -> String {
        String(decoding: (try? JSONEncoder().encode(string)) ?? Data(), as: UTF8.self)
    }
}
