import Synchronization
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

    private func makeForge(scope: String = "acme/widgets") -> GitHubForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = GitHubClient(
            credentials: GitHubCredentials(token: "t", scope: scope),
            session: URLSession(configuration: config))
        return GitHubForge(
            credentials: .github(token: "t", scope: scope), labels: ["macos"], client: client)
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

    /// Every request a lookup sends, as path and query. The scope has `repositories`, each with 1,000 completed runs
    /// that have ended one after the other, the newest in the last repository.
    private func requests(scope: String, repositories: Int, headers: [String: String] = [:], lookups: Int = 1)
        async -> [String]
    {
        let sent = Mutex<[String]>([])
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            sent.withLock { $0.append("\(path)?\(request.url?.query ?? "")") }
            if path.hasSuffix("/repos") {
                let names = (0..<repositories).map { #"{"full_name":"acme/r\#($0)"}"# }
                return (200, Data("[\(names.joined(separator: ","))]".utf8), headers)
            }
            guard path.hasSuffix("/actions/runs") else {
                return (200, Data(#"{"total_count":0,"jobs":[]}"#.utf8), headers)
            }
            guard request.url?.query?.contains("status=completed") == true else {
                return (200, Data(#"{"total_count":0,"workflow_runs":[]}"#.utf8), headers)
            }
            let repository = Int(path.split(separator: "/")[2].dropFirst()) ?? 0
            let runs = (0..<20).map {
                #"{"id":\#(repository * 100 + $0),"updated_at":"2026-10-\#(10 + repository)T10:00:\#(59 - $0)Z"}"#
            }
            let body = #"{"total_count":1000,"workflow_runs":[\#(runs.joined(separator: ","))]}"#
            return (200, Data(body.utf8), headers)
        }
        let forge = makeForge(scope: scope)
        for _ in 0..<lookups { _ = await forge.runnersReportedFinished(["kinhin-9"]) }
        return sent.withLock { $0 }
    }

    func testOnlyTheNewestCompletedRunsAreRead() async {
        let sent = await requests(scope: "acme/widgets", repositories: 1)
        XCTAssertEqual(
            sent.filter { $0.contains("status=completed") },
            ["/repos/acme/widgets/actions/runs?status=completed&per_page=20&page=1"])
        XCTAssertEqual(sent.count, 22)
    }

    /// One list of each status per repository, and the jobs of 20 runs, whichever repository they ran in.
    func testAnOrganizationIsSearchedInItsNewestRuns() async {
        let sent = await requests(scope: "acme", repositories: 3)
        XCTAssertEqual(sent.filter { $0.contains("status=completed") }.count, 3)
        let jobs = sent.filter { $0.contains("/jobs") }
        XCTAssertEqual(jobs.count, 20)
        XCTAssertTrue(jobs.allSatisfy { $0.hasPrefix("/repos/acme/r2/") }, "\(jobs)")
    }

    func testALowBudgetIsNotSpentOnTheSearch() async {
        func headers(resetIn seconds: TimeInterval) -> [String: String] {
            let reset = Int(Date().addingTimeInterval(seconds).timeIntervalSince1970)
            return ["X-RateLimit-Remaining": "400", "X-RateLimit-Limit": "5000", "X-RateLimit-Reset": "\(reset)"]
        }
        // The first search tells that the budget is low.
        let low = await requests(scope: "acme/widgets", repositories: 1, headers: headers(resetIn: 600), lookups: 2)
        XCTAssertEqual(low.count, 22)
        let reset = await requests(scope: "acme/widgets", repositories: 1, headers: headers(resetIn: -1), lookups: 2)
        XCTAssertEqual(reset.count, 44)
    }
}
