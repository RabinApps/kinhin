import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Finished-job history reads for ETA rebuild: Azure DevOps uses the pool's
/// recent completed job requests, filtered by label demands and finish time.
final class AzureDevOpsFinishedJobsTests: XCTestCase {
    private let pool = AzureDevOpsPool(id: 12, name: "Mac Fleet")

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge(labels: [String] = ["kinhin"]) -> AzureDevOpsForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let credentials = AzureDevOpsCredentials(
            token: "pat", scope: "Mac Fleet", instance: "https://dev.azure.com/acme/")
        let client = AzureDevOpsClient(credentials: credentials, session: URLSession(configuration: config))
        return AzureDevOpsForge(
            credentials: ForgeCredentials(
                forge: .azuredevops, token: "pat", scope: "Mac Fleet", instance: "https://dev.azure.com/acme/"),
            labels: labels, client: client, pool: pool, account: "ado", listTTL: 0)
    }

    func testFinishedJobsMapsRecentMatchingRequestsAndHonoursSinceAndLimit() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/acme/_apis/distributedtask/pools/12/jobrequests")
            XCTAssertTrue(request.url?.query?.contains("completedRequestCount=100") == true, request.url?.query ?? "")
            let body = """
                {"count":6,"value":[
                  {"requestId":1,"jobName":"Build","assignTime":"2026-10-02T10:00:00Z",
                   "finishTime":"2026-10-02T10:05:00Z","queueTime":"2026-10-02T09:59:00Z","result":"succeeded",
                   "demands":["kinhin"],"owner":{"id":7,"name":"ios-app"},"definition":{"name":"ios-app"}},
                  {"requestId":2,"jobName":"Test","assignTime":"2026-10-02T10:00:00Z",
                   "finishTime":"2026-10-02T10:10:00Z","result":"failed",
                   "demands":["kinhin"],"owner":{"id":8,"name":"ios-app"},"definition":{"name":"ios-app"}},
                  {"requestId":3,"jobName":"Other","assignTime":"2026-10-02T10:00:00Z",
                   "finishTime":"2026-10-02T10:15:00Z","result":"succeeded",
                   "demands":["linux"],"owner":{"id":9,"name":"other"},"definition":{"name":"other"}},
                  {"requestId":4,"jobName":"Old","assignTime":"2026-10-02T08:00:00Z",
                   "finishTime":"2026-10-02T09:00:00Z","result":"succeeded",
                   "demands":["kinhin"],"owner":{"id":10,"name":"ios-app"},"definition":{"name":"ios-app"}},
                  {"requestId":5,"jobName":"Live","assignTime":"2026-10-02T10:20:00Z",
                   "demands":["kinhin"],"owner":{"id":11,"name":"ios-app"},"definition":{"name":"ios-app"}},
                  {"requestId":6,"jobName":"Deploy","assignTime":"2026-10-02T10:15:00Z",
                   "finishTime":"2026-10-02T10:20:00Z","result":"succeeded",
                   "demands":["kinhin"],"owner":{"id":12,"name":"ios-app"},"definition":{"name":"ios-app"}}
                ]}
                """
            return (200, Data(body.utf8), [:])
        }
        let since = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-02T09:30:00Z"))
        let jobs = try await makeForge().finishedJobs(since: since, limit: 2)
        XCTAssertEqual(jobs?.map { $0.correlation.jobID }, ["6", "2"])
        let newest = try XCTUnwrap(jobs?.first)
        XCTAssertEqual(newest.correlation.runID, "12")
        XCTAssertEqual(newest.correlation.repository, "ios-app")
        XCTAssertEqual(newest.correlation.jobName, "Deploy")
        XCTAssertEqual(newest.outcome.result, .success)
        XCTAssertEqual(
            try XCTUnwrap(newest.outcome.completedAt).timeIntervalSince(try XCTUnwrap(newest.outcome.startedAt)), 300)
        let failed = try XCTUnwrap(jobs?.last)
        XCTAssertEqual(failed.outcome.result, .failure)
        XCTAssertEqual(failed.correlation.runID, "8")
    }

    func testFinishedJobsCapsCompletedRequestWindowAt200() async throws {
        StubProtocol.handler = { request in
            XCTAssertTrue(request.url?.query?.contains("completedRequestCount=200") == true, request.url?.query ?? "")
            return (200, Data(#"{"count":0,"value":[]}"#.utf8), [:])
        }
        let jobs = try await makeForge().finishedJobs(since: .distantFuture, limit: 500)
        XCTAssertEqual(jobs?.isEmpty, true)
    }

    func testFinishedJobsMissingPoolEndpointReturnsNil() async throws {
        StubProtocol.handler = { _ in (404, Data(), [:]) }
        let jobs = try await makeForge().finishedJobs(since: .distantPast, limit: 10)
        XCTAssertNil(jobs)
    }

    func testFinishedJobsZeroLimitMakesNoRequest() async throws {
        StubProtocol.handler = { _ in
            XCTFail("no request is made for a zero limit")
            return (200, Data(#"{"count":0,"value":[]}"#.utf8), [:])
        }
        let jobs = try await makeForge().finishedJobs(since: .distantPast, limit: 0)
        XCTAssertEqual(jobs?.isEmpty, true)
    }
}
