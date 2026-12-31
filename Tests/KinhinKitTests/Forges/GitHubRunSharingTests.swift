import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The runs read in one poll are shared between the repositories of an organization.
final class GitHubRunSharingTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    /// `busy`, the most recently pushed, has more queued runs than one poll reads. Every run has one job, with its ID.
    func testABusyRepositoryLeavesRoomForTheOthers() async throws {
        let queued = ["busy": Array(1...65), "small": [101, 102], "other": [201]]
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/orgs/acme/repos" {
                let names = ["busy", "small", "other"].map { #"{"full_name":"acme/\#($0)"}"# }
                return (200, Data("[\(names.joined(separator: ","))]".utf8), [:])
            }
            let parts = path.split(separator: "/").map(String.init)
            if path.hasSuffix("/actions/runs") {
                let isQueued = request.url?.query?.contains("status=queued") == true
                let ids = isQueued ? queued[parts[2]] ?? [] : []
                let runs = ids.map { #"{"id":\#($0)}"# }.joined(separator: ",")
                return (200, Data(#"{"total_count":\#(ids.count),"workflow_runs":[\#(runs)]}"#.utf8), [:])
            }
            if path.hasSuffix("/jobs") {
                let id = parts[parts.count - 2]
                let job = #"{"id":\#(id),"run_id":\#(id),"name":"j","status":"queued","labels":["kinhin"]}"#
                return (200, Data(#"{"jobs":[\#(job)]}"#.utf8), [:])
            }
            return (404, Data(), [:])
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GitHubClient(
            credentials: GitHubCredentials(token: "t", scope: "acme"), session: URLSession(configuration: config))

        let jobs = try await client.queuedJobs(matching: ["kinhin"])
        XCTAssertEqual(jobs.map(\.jobID), Array(1...47) + [101, 102, 201])
        // What `kinhin skip` and the in-progress reads use.
        let runs = try await client.runs(status: "queued")
        XCTAssertEqual(runs.map(\.id), Array(1...47) + [101, 102, 201])
    }
}
