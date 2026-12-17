import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Finished-job history reads for ETA rebuild: GitHub completes jobs filtered
/// by finish time, mapped to forge-neutral outcomes with steps.
final class GitHubFinishedJobsTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge() -> GitHubForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GitHubClient(
            credentials: GitHubCredentials(token: "t", scope: "acme/widgets"),
            session: URLSession(configuration: config))
        return GitHubForge(
            credentials: .github(token: "t", scope: "acme/widgets"), labels: ["macos"], client: client)
    }

    private static func json(_ body: String) -> (Int, Data, [String: String]) { (200, Data(body.utf8), [:]) }

    func testFinishedJobsMapsCompletedJobsWithinSinceWithSteps() async throws {
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/actions/runs") {
                return Self.json(#"{"total_count":1,"workflow_runs":[{"id":5,"head_branch":"main"}]}"#)
            }
            return Self.json(
                #"""
                {"total_count":3,"jobs":[
                 {"id":11,"run_id":5,"name":"build","status":"completed","conclusion":"success",
                  "started_at":"2026-10-02T10:00:00Z","completed_at":"2026-10-02T10:05:00Z",
                  "steps":[{"name":"Checkout","status":"completed","conclusion":"success","number":1,
                            "started_at":"2026-10-02T10:00:01Z","completed_at":"2026-10-02T10:00:05Z"}]},
                 {"id":12,"run_id":5,"name":"old","status":"completed","conclusion":"failure",
                  "started_at":"2026-10-02T09:00:00Z","completed_at":"2026-10-02T09:01:00Z"},
                 {"id":13,"run_id":5,"name":"live","status":"in_progress","conclusion":null,
                  "started_at":"2026-10-02T10:06:00Z","completed_at":null}
                ]}
                """#)
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 10)
        XCTAssertEqual(jobs?.count, 1)
        let job = try XCTUnwrap(jobs?.first)
        XCTAssertEqual(job.correlation.runID, "5")
        XCTAssertEqual(job.correlation.jobID, "11")
        XCTAssertEqual(job.correlation.repository, "acme/widgets")
        XCTAssertEqual(job.outcome.result, .success)
        XCTAssertEqual(
            try XCTUnwrap(job.outcome.completedAt).timeIntervalSince(try XCTUnwrap(job.outcome.startedAt)), 300)
        XCTAssertEqual(job.outcome.steps.map(\.name), ["Checkout"])
        XCTAssertEqual(job.outcome.steps.first?.state, .succeeded)
        XCTAssertEqual(
            try XCTUnwrap(job.outcome.steps.first?.finishedAt).timeIntervalSince(
                try XCTUnwrap(job.outcome.steps.first?.startedAt)), 4)
    }

    func testFinishedJobsReturnsNewestFirstAndHonoursLimit() async throws {
        StubProtocol.handler = { request in
            if request.url?.path.hasSuffix("/actions/runs") == true {
                return Self.json(#"{"total_count":1,"workflow_runs":[{"id":5,"head_branch":"main"}]}"#)
            }
            return Self.json(
                #"""
                {"total_count":3,"jobs":[
                 {"id":11,"run_id":5,"name":"a","status":"completed","conclusion":"success",
                  "started_at":"2026-10-02T10:00:00Z","completed_at":"2026-10-02T10:03:00Z"},
                 {"id":12,"run_id":5,"name":"b","status":"completed","conclusion":"success",
                  "started_at":"2026-10-02T10:04:00Z","completed_at":"2026-10-02T10:10:00Z"},
                 {"id":13,"run_id":5,"name":"c","status":"completed","conclusion":"success",
                  "started_at":"2026-10-02T10:11:00Z","completed_at":"2026-10-02T10:12:00Z"}
                ]}
                """#)
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 2)
        XCTAssertEqual(jobs?.map { $0.correlation.jobID }, ["13", "12"])
    }
}
