import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// GitHub assigns a job to any runner carrying all of its `runs-on:` labels, and a fleet's runners can carry labels
/// the fleet's own set lacks (a Linux container pool's `linux`, a general name). Running jobs therefore come back
/// unfiltered, for attribution to match by runner name; queued demand still filters by the fleet's labels.
final class GitHubForgeRunningJobsTests: XCTestCase {
    func testRunningJobsKeepAJobThatLacksAFleetLabelWhileDemandStillFilters() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let forge = GitHubForge(
            credentials: .github(token: "t", scope: "acme/api"), labels: ["self-hosted", "macOS", "arm64"],
            client: GitHubClient(
                credentials: GitHubCredentials(token: "t", scope: "acme/api"),
                session: URLSession(configuration: config)))
        StubProtocol.handler = { request in
            switch request.url?.path ?? "" {
            case "/repos/acme/api/actions/runs":
                return (200, Data(#"{"total_count":1,"workflow_runs":[{"id":9}]}"#.utf8), [:])
            case "/repos/acme/api/actions/runs/9/jobs":
                let jobs = """
                    {"jobs":[
                    {"id":1,"run_id":9,"name":"site","status":"in_progress","labels":["self-hosted","linux"],
                    "runner_name":"kinhin-1-a"},
                    {"id":2,"run_id":9,"name":"docs","status":"queued","labels":["self-hosted","linux"]}]}
                    """
                return (200, Data(jobs.utf8), [:])
            default:
                return (404, Data(), [:])
            }
        }
        defer { StubProtocol.handler = nil }

        let running = try await forge.runningJobs()
        XCTAssertEqual(running.map(\.name), ["site"])
        XCTAssertEqual(running.first?.runnerName, "kinhin-1-a")
        let queued = try await forge.queuedJobs()
        XCTAssertTrue(queued.isEmpty, "queued demand keeps the fleet-label filter")
    }
}
