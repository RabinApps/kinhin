import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Finished-job history reads for ETA rebuild: Buildkite lists passed builds
/// finished since the lookback cutoff and maps their successful script jobs.
final class BuildkiteFinishedJobsTests: XCTestCase {
    private let cluster = BuildkiteCluster(id: "c-1", name: "Mac Fleet")

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge() -> BuildkiteForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return BuildkiteForge(
            credentials: ForgeCredentials(forge: .buildkite, token: "bkua", scope: "acme/Mac Fleet"),
            labels: ["queue=kinhin"],
            client: BuildkiteClient(
                credentials: BuildkiteCredentials(token: "bkua", scope: "acme/Mac Fleet"),
                session: URLSession(configuration: config)),
            cluster: cluster, agentToken: "bkct", account: "ci", listTTL: 0)
    }

    func testFinishedJobsMapsPassedScriptJobsInCluster() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/v2/organizations/acme/builds")
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            XCTAssertEqual(query.first { $0.name == "state" }?.value, "passed")
            XCTAssertEqual(query.first { $0.name == "finished_from" }?.value, "2026-10-02T09:30:00Z")
            XCTAssertEqual(query.first { $0.name == "per_page" }?.value, "100")
            let body = """
                [{"pipeline":{"slug":"ios","name":"iOS"},"number":12,"state":"passed",
                  "finished_at":"2026-10-02T10:06:00Z","jobs":[
                  {"id":"j1","type":"script","name":"Test","state":"passed","exit_status":0,
                   "cluster_id":"c-1","runnable_at":"2026-10-02T09:59:00Z",
                   "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:05:00Z"},
                  {"id":"j2","type":"script","name":"Failed","state":"failed","exit_status":1,
                   "cluster_id":"c-1","started_at":"2026-10-02T10:00:00Z",
                   "finished_at":"2026-10-02T10:04:00Z"},
                  {"id":"j3","type":"waiter","name":"Wait","state":"passed","cluster_id":"c-1",
                   "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:01:00Z"},
                  {"id":"j4","type":"script","name":"Other cluster","state":"passed","exit_status":0,
                   "cluster_id":"c-other","started_at":"2026-10-02T10:00:00Z",
                   "finished_at":"2026-10-02T10:05:00Z"},
                  {"id":"j5","type":"script","name":"Old","state":"passed","exit_status":0,
                   "cluster_id":"c-1","started_at":"2026-10-02T09:00:00Z",
                   "finished_at":"2026-10-02T09:01:00Z"},
                  {"id":"j6","type":"script","name":"No times","state":"passed","exit_status":0,
                   "cluster_id":"c-1"}
                ]}]
                """
            return (200, Data(body.utf8), [:])
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 10)
        XCTAssertEqual(jobs?.count, 1)
        let job = try XCTUnwrap(jobs?.first)
        XCTAssertEqual(job.correlation.jobID, "j1")
        XCTAssertEqual(job.correlation.runID, "12")
        XCTAssertEqual(job.correlation.repository, "ios")
        XCTAssertEqual(job.correlation.workflow, "ios")
        XCTAssertEqual(job.correlation.jobName, "Test")
        XCTAssertNotNil(job.correlation.enqueuedAt)
        XCTAssertEqual(job.outcome.result, .success)
        XCTAssertEqual(
            try XCTUnwrap(job.outcome.completedAt).timeIntervalSince(try XCTUnwrap(job.outcome.startedAt)), 300)
    }

    func testFinishedJobsSortsNewestFirstAndHonoursLimit() async throws {
        StubProtocol.handler = { _ in
            let body = """
                [{"pipeline":{"slug":"ios"},"number":5,"state":"passed","jobs":[
                  {"id":"j1","type":"script","name":"a","state":"passed","exit_status":0,"cluster_id":"c-1",
                   "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:03:00Z"},
                  {"id":"j2","type":"script","name":"b","state":"passed","exit_status":0,"cluster_id":"c-1",
                   "started_at":"2026-10-02T10:05:00Z","finished_at":"2026-10-02T10:10:00Z"},
                  {"id":"j3","type":"script","name":"c","state":"passed","exit_status":0,"cluster_id":"c-1",
                   "started_at":"2026-10-02T10:11:00Z","finished_at":"2026-10-02T10:12:00Z"}
                ]}]
                """
            return (200, Data(body.utf8), [:])
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 2)
        XCTAssertEqual(jobs?.map { $0.correlation.jobID }, ["j3", "j2"])
    }

    func testFinishedJobsFollowsPaginationLinks() async throws {
        StubProtocol.handler = { request in
            let page = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "page" }?.value
            if page == "2" {
                let body = """
                    [{"pipeline":{"slug":"ios"},"number":2,"state":"passed","jobs":[
                      {"id":"j2","type":"script","name":"new","state":"passed","exit_status":0,
                       "cluster_id":"c-1","started_at":"2026-10-02T10:05:00Z",
                       "finished_at":"2026-10-02T10:10:00Z"}]}]
                    """
                return (200, Data(body.utf8), [:])
            }
            let body = """
                [{"pipeline":{"slug":"ios"},"number":1,"state":"passed","jobs":[
                  {"id":"j1","type":"script","name":"old","state":"passed","exit_status":0,
                   "cluster_id":"c-1","started_at":"2026-10-02T10:00:00Z",
                   "finished_at":"2026-10-02T10:03:00Z"}]}]
                """
            let next = #"<https://api.buildkite.com/v2/organizations/acme/builds?page=2>; rel="next""#
            return (200, Data(body.utf8), ["Link": next])
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 10)
        XCTAssertEqual(jobs?.map { $0.correlation.jobID }, ["j2", "j1"])
    }

    func testFinishedJobsReturnsEmptyWithoutRequestWhenLimitIsZero() async throws {
        StubProtocol.handler = { _ in
            XCTFail("limit 0 must not call the API")
            return (500, Data(), [:])
        }
        let jobs = try await makeForge().finishedJobs(since: .distantPast, limit: 0)
        XCTAssertEqual(jobs?.count, 0)
    }
}
