import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Requeue and skip through `GitHubForge` against a stubbed GitHub: the tests assert the REST calls themselves
/// (method and path), because a fake client cannot tell a real endpoint from one GitHub does not have.
final class GitHubQueueActionTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func forge() -> GitHubForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        var client = GitHubClient(
            credentials: GitHubCredentials(token: "t", scope: "acme/widgets"),
            session: URLSession(configuration: config))
        client.retryPolicy = ForgeRetryPolicy(retries: 0)
        client.cancelPollInterval = .milliseconds(1)
        client.maxCancelPolls = 5
        return GitHubForge(credentials: .github(token: "t", scope: "acme/widgets"), labels: ["kinhin"], client: client)
    }

    /// One run (`401`) that GitHub lists as `queued`, with `jobStatuses` for its jobs. The run reads `completed`
    /// once `completedAfterPolls` reads of it have followed the cancel (nil: it never completes). `failing` maps
    /// `"POST <path>"` to the status that call answers. Returns the log of every request, `"METHOD path"`.
    private func stubGitHub(
        jobStatuses: [String], completedAfterPolls: Int? = 1, failing: [String: Int] = [:]
    ) -> Locked<[String]> {
        let log = Locked<[String]>([])
        let cancelled = Locked(false)
        let polls = Locked(0)
        let jobs = jobStatuses.enumerated().map {
            #"{"id":\#($0.offset + 1),"run_id":401,"name":"j\#($0.offset)","status":"\#($0.element)","labels":["kinhin"]}"#
        }.joined(separator: ",")
        StubProtocol.handler = { request in
            let method = request.httpMethod ?? "GET"
            let path = request.url?.path ?? ""
            log.withLock { $0.append("\(method) \(path)") }
            if let status = failing["\(method) \(path)"] { return (status, Data(), [:]) }
            let runs = "/repos/acme/widgets/actions/runs"
            switch (method, path) {
            case ("GET", runs):
                let status = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "status" }?.value
                let body =
                    status == "queued"
                    ? #"{"total_count":1,"workflow_runs":[{"id":401,"repository":{"full_name":"acme/widgets"}}]}"#
                    : #"{"total_count":0,"workflow_runs":[]}"#
                return (200, Data(body.utf8), [:])
            case ("GET", "\(runs)/401/jobs"):
                return (200, Data(#"{"jobs":[\#(jobs)]}"#.utf8), [:])
            case ("GET", "\(runs)/401"):
                let seen = polls.withLock { n -> Int in
                    if cancelled.withLock({ $0 }) { n += 1 }
                    return n
                }
                let done = completedAfterPolls.map { seen >= $0 } ?? false
                return (200, Data(#"{"id":401,"status":"\#(done ? "completed" : "in_progress")"}"#.utf8), [:])
            case ("POST", "\(runs)/401/cancel"):
                cancelled.withLock { $0 = true }
                return (202, Data(), [:])
            case ("POST", "\(runs)/401/rerun"):
                return (201, Data(), [:])
            default:
                return (404, Data(), [:])
            }
        }
        return log
    }

    private func posts(_ log: Locked<[String]>) -> [String] {
        log.withLock { $0.filter { $0.hasPrefix("POST") } }
    }

    private let base = "/repos/acme/widgets/actions/runs/401"

    // MARK: - #238: never cancel a run that has a job in progress

    func testRequeueLeavesAQueuedRunWithAnInProgressJobAlone() async throws {
        let log = stubGitHub(jobStatuses: ["in_progress", "queued"])
        try await forge().userRequeueQueuedJobs()
        XCTAssertEqual(posts(log), [], "cancelling would kill the running job")
    }

    func testSkipLeavesAQueuedRunWithAnInProgressJobAlone() async throws {
        let log = stubGitHub(jobStatuses: ["in_progress", "queued"])
        try await forge().userSkipQueuedJobs()
        XCTAssertEqual(posts(log), [])
    }

    // MARK: - #239: real endpoints, requeue reruns, failures surface

    func testRequeueCancelsWaitsForCompletionThenReruns() async throws {
        let log = stubGitHub(jobStatuses: ["queued"], completedAfterPolls: 2)
        try await forge().userRequeueQueuedJobs()
        XCTAssertEqual(posts(log), ["POST \(base)/cancel", "POST \(base)/rerun"])
        let calls = log.withLock { $0 }
        let cancelIndex = try XCTUnwrap(calls.firstIndex(of: "POST \(base)/cancel"))
        let rerunIndex = try XCTUnwrap(calls.firstIndex(of: "POST \(base)/rerun"))
        XCTAssertGreaterThanOrEqual(
            calls[cancelIndex..<rerunIndex].filter { $0 == "GET \(base)" }.count, 2,
            "the rerun waits until the run reads completed")
    }

    func testSkipCancelsTheRunAndNeverCallsDisable() async throws {
        let log = stubGitHub(jobStatuses: ["queued"])
        try await forge().userSkipQueuedJobs()
        XCTAssertEqual(posts(log), ["POST \(base)/cancel"])
        XCTAssertFalse(log.withLock { $0 }.contains { $0.hasSuffix("/disable") })
    }

    func testSkipSurfacesARejectedCancel() async {
        _ = stubGitHub(jobStatuses: ["queued"], failing: ["POST \(base)/cancel": 403])
        do {
            try await forge().userSkipQueuedJobs()
            XCTFail("a rejected cancel must not report success")
        } catch {
            guard case .forbidden = error as? GitHubError else { return XCTFail("\(error)") }
        }
    }

    func testSkipSurfacesAMissingRun() async {
        _ = stubGitHub(jobStatuses: ["queued"], failing: ["POST \(base)/cancel": 404])
        do {
            try await forge().userSkipQueuedJobs()
            XCTFail("a 404 must not report success")
        } catch {
            guard case .notFound = error as? GitHubError else { return XCTFail("\(error)") }
        }
    }

    func testRequeueSurfacesARejectedRerun() async {
        _ = stubGitHub(jobStatuses: ["queued"], failing: ["POST \(base)/rerun": 403])
        do {
            try await forge().userRequeueQueuedJobs()
            XCTFail("a rejected rerun must not report success")
        } catch {
            guard case .forbidden = error as? GitHubError else { return XCTFail("\(error)") }
        }
    }

    func testRequeueSurfacesARunThatNeverFinishesCancelling() async {
        let log = stubGitHub(jobStatuses: ["queued"], completedAfterPolls: nil)
        do {
            try await forge().userRequeueQueuedJobs()
            XCTFail("a run that is still cancelling must not be reported requeued")
        } catch {
            XCTAssertEqual(error as? GitHubError, .queueActionTimedOut(runID: 401), "\(error)")
        }
        XCTAssertEqual(posts(log), ["POST \(base)/cancel"], "no rerun of a run that has not stopped")
    }
}
