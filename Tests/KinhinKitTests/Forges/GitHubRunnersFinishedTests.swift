import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A runner that ran its one job and deregistered is reported as finished, so the lifecycle logs "jobs finished"
/// rather than "runners vanished". A runner whose job is still running is not.
final class GitHubRunnersFinishedTests: XCTestCase {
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

    func testOnlyTheRunnerWhoseJobCompletedIsReportedFinished() async {
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/actions/runs") {
                return Self.json(
                    #"{"total_count":1,"workflow_runs":[{"id":5,"head_branch":"main","head_sha":"abcdef1234567"}]}"#)
            }
            return Self.json(
                #"""
                {"total_count":2,"jobs":[
                 {"id":11,"run_id":5,"name":"plan","status":"completed","conclusion":"success","runner_name":"kinhin-1",
                  "started_at":"2026-10-02T10:00:00Z","completed_at":"2026-10-02T10:00:27Z","steps":[]},
                 {"id":12,"run_id":5,"name":"build","status":"in_progress","conclusion":null,"runner_name":"kinhin-2",
                  "started_at":"2026-10-02T10:00:00Z","completed_at":null,"steps":[]}
                ]}
                """#)
        }
        let finished = await makeForge().runnersReportedFinished(["kinhin-1", "kinhin-2"])
        XCTAssertEqual(finished, ["kinhin-1"])
    }

    func testARunnerWithNoJobOnGitHubIsNotReportedFinished() async {
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/actions/runs") {
                return Self.json(#"{"total_count":0,"workflow_runs":[]}"#)
            }
            return Self.json(#"{"total_count":0,"jobs":[]}"#)
        }
        let finished = await makeForge().runnersReportedFinished(["kinhin-9"])
        XCTAssertEqual(finished, [])
    }
}
