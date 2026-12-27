import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Finished-job history reads for ETA rebuild: GitLab lists successful jobs
/// finished since the lookback cutoff with their start and finish times.
final class GitLabFinishedJobsTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge() -> GitLabForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GitLabClient(
            credentials: GitLabCredentials(token: "glpat", scope: "acme/api"),
            session: URLSession(configuration: config))
        return GitLabForge(
            credentials: .gitlab(token: "glpat", scope: "acme/api", instance: GitLabCredentials.defaultInstance),
            labels: ["macos"], poolLabels: [], client: client, scope: .project(id: 7, path: "acme/api"),
            runnerListTTL: 0)
    }

    func testFinishedJobsListsSuccessfulJobsWithinSince() async throws {
        StubProtocol.handler = { request in
            let query = request.url?.query ?? ""
            XCTAssertTrue(
                query.contains("scope%5B%5D=success") || query.contains("scope[]=success"),
                "the query asks GitLab for successful jobs")
            let json = """
                [
                  {"id": 55, "started_at": "2026-10-02T10:00:00.000Z",
                   "finished_at": "2026-10-02T10:01:00.000Z", "pipeline": {"id": 9}},
                  {"id": 54, "started_at": "2026-10-02T09:00:00.000Z",
                   "finished_at": "2026-10-02T09:01:00.000Z", "pipeline": {"id": 8}}
                ]
                """
            return (200, Data(json.utf8), [:])
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 10)
        XCTAssertEqual(jobs?.count, 1)
        let job = try XCTUnwrap(jobs?.first)
        XCTAssertEqual(job.correlation.runID, "9")
        XCTAssertEqual(job.correlation.jobID, "55")
        XCTAssertEqual(job.correlation.repository, "acme/api")
        XCTAssertEqual(job.outcome.result, .success)
        XCTAssertEqual(
            try XCTUnwrap(job.outcome.completedAt).timeIntervalSince(try XCTUnwrap(job.outcome.startedAt)), 60)
    }
}
