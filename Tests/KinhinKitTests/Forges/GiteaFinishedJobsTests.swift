import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Finished-job history reads for ETA rebuild: Gitea 1.25+ filters
/// `/actions/jobs` by status and reports job-level times; Forgejo is skipped.
final class GiteaFinishedJobsTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge(scope: String = "acme/api", forge: ForgeID = .gitea) -> GiteaForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let instance = "https://gitea.example.com"
        let client = GiteaClient(
            credentials: GiteaCredentials(token: "gt", scope: scope, instance: instance, forge: forge),
            session: URLSession(configuration: config))
        return GiteaForge(
            credentials: ForgeCredentials(forge: forge, token: "gt", scope: scope, instance: instance),
            labels: ["macos"], client: client, registrationToken: "reg")
    }

    func testFinishedJobsMapsRecentGiteaJobsWithSteps() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/api/v1/repos/acme/api/actions/jobs")
            let query = request.url?.query ?? ""
            XCTAssertTrue(query.contains("status=success"), query)
            XCTAssertTrue(query.contains("sort=id"), query)
            XCTAssertTrue(query.contains("order=desc"), query)
            let body = """
                {"total_count":2,"jobs":[
                  {"id":12,"run_id":7,"name":"build","status":"completed","conclusion":"success",
                   "created_at":"2026-10-02T09:59:00Z","started_at":"2026-10-02T10:00:00Z",
                   "completed_at":"2026-10-02T10:05:00Z",
                   "url":"https://gitea.example.com/api/v1/repos/acme/api/actions/jobs/12",
                   "steps":[{"name":"Checkout","number":0,"status":"completed","conclusion":"success",
                             "started_at":"2026-10-02T10:00:01Z","completed_at":"2026-10-02T10:00:05Z"}]},
                  {"id":11,"run_id":6,"name":"old","status":"completed","conclusion":"success",
                   "started_at":"2026-10-02T09:00:00Z","completed_at":"2026-10-02T09:01:00Z"}
                ]}
                """
            return (200, Data(body.utf8), [:])
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 10)
        XCTAssertEqual(jobs?.count, 1)
        let job = try XCTUnwrap(jobs?.first)
        XCTAssertEqual(job.correlation.jobID, "12")
        XCTAssertEqual(job.correlation.runID, "7")
        XCTAssertEqual(job.correlation.repository, "acme/api")
        XCTAssertEqual(job.correlation.jobName, "build")
        XCTAssertNotNil(job.correlation.enqueuedAt)
        XCTAssertEqual(job.outcome.result, .success)
        XCTAssertEqual(
            try XCTUnwrap(job.outcome.completedAt).timeIntervalSince(try XCTUnwrap(job.outcome.startedAt)), 300)
        XCTAssertEqual(job.outcome.steps.map(\.name), ["Checkout"])
        XCTAssertEqual(job.outcome.steps.first?.state, .succeeded)
    }

    func testFinishedJobsReadsNewestPagesFromAscendingOlderGitea() async throws {
        let oldJobs = (1...50).map { id in
            """
            {"id":\(id),"run_id":\(id),"name":"old","status":"completed","conclusion":"success",
             "started_at":"2026-09-01T10:00:00Z","completed_at":"2026-09-01T10:01:00Z"}
            """
        }.joined(separator: ",")
        StubProtocol.handler = { request in
            let query = request.url?.query ?? ""
            if query.contains("page=1&") {
                return (200, Data("{\"total_count\":51,\"jobs\":[\(oldJobs)]}".utf8), [:])
            }
            XCTAssertTrue(query.contains("page=2&"), query)
            let body = """
                {"total_count":51,"jobs":[{"id":51,"run_id":9,"name":"new","status":"completed",
                  "conclusion":"success","started_at":"2026-10-02T10:00:00Z",
                  "completed_at":"2026-10-02T10:02:00Z"}]}
                """
            return (200, Data(body.utf8), [:])
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 10)
        XCTAssertEqual(jobs?.map { $0.correlation.jobID }, ["51"])
        let job = try XCTUnwrap(jobs?.first)
        XCTAssertEqual(
            try XCTUnwrap(job.outcome.completedAt).timeIntervalSince(try XCTUnwrap(job.outcome.startedAt)), 120)
    }

    func testOrgScopeUsesOrgJobsPathAndReadsRepositoryFromJobURL() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/api/v1/orgs/acme/actions/jobs")
            let body = """
                {"total_count":1,"jobs":[{"id":12,"run_id":7,"name":"build","status":"completed",
                  "conclusion":"success","started_at":"2026-10-02T10:00:00Z",
                  "completed_at":"2026-10-02T10:05:00Z",
                  "url":"https://gitea.example.com/api/v1/repos/acme/api/actions/jobs/12"}]}
                """
            return (200, Data(body.utf8), [:])
        }
        let jobs = try await makeForge(scope: "acme").finishedJobs(since: .distantPast, limit: 10)
        XCTAssertEqual(jobs?.first?.correlation.repository, "acme/api")
    }

    func testOldGiteaNotFoundReturnsNil() async throws {
        StubProtocol.handler = { _ in (404, Data(), [:]) }
        let jobs = try await makeForge().finishedJobs(since: .distantPast, limit: 10)
        XCTAssertNil(jobs)
    }

    func testForgejoDoesNotReadJobsEndpoint() async throws {
        StubProtocol.handler = { _ in
            XCTFail("Forgejo must not call /actions/jobs")
            return (404, Data(), [:])
        }
        let jobs = try await makeForge(forge: .forgejo).finishedJobs(since: .distantPast, limit: 10)
        XCTAssertNil(jobs)
    }
}
