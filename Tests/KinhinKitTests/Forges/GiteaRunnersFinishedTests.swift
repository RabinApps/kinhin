import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A one-job runner whose job finished before any poll saw it busy is reported as finished, so the lifecycle logs
/// "jobs finished" rather than "runners vanished". A runner whose job is still running is not.
final class GiteaRunnersFinishedTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge() -> GiteaForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let credentials = GiteaCredentials(token: "t", scope: "acme", instance: "https://forge.example", forge: .gitea)
        return GiteaForge(
            credentials: ForgeCredentials(forge: .gitea, token: "t", scope: "acme", instance: "https://forge.example"),
            labels: [], client: GiteaClient(credentials: credentials, session: URLSession(configuration: config)),
            registrationToken: "r")
    }

    private static func json(_ body: String) -> (Int, Data, [String: String]) { (200, Data(body.utf8), [:]) }

    func testAFinishedJobOfAListedRunnerIsReportedFinished() async {
        StubProtocol.handler = { request in
            guard request.url?.path.hasSuffix("/actions/jobs") == true else { return (404, Data(), [:]) }
            return Self.json(
                #"""
                {"total_count":2,"jobs":[
                 {"id":21,"name":"build","status":"completed","conclusion":"success","runner_name":"kinhin-1"},
                 {"id":22,"name":"test","status":"in_progress","runner_name":"kinhin-2"}
                ]}
                """#)
        }
        let finished = await makeForge().runnersReportedFinished(["kinhin-1", "kinhin-2"])
        XCTAssertEqual(finished, ["kinhin-1"])
    }

    func testARunningJobIsNotReportedFinished() async {
        StubProtocol.handler = { request in
            guard request.url?.path.hasSuffix("/actions/jobs") == true else { return (404, Data(), [:]) }
            return Self.json(
                #"""
                {"total_count":1,"jobs":[
                 {"id":31,"name":"build","status":"in_progress","runner_name":"kinhin-1"}
                ]}
                """#)
        }
        let finished = await makeForge().runnersReportedFinished(["kinhin-1"])
        XCTAssertEqual(finished, [])
    }

    func testAnErrorYieldsAnEmptySet() async {
        StubProtocol.handler = { _ in (500, Data(), [:]) }
        let finished = await makeForge().runnersReportedFinished(["kinhin-1"])
        XCTAssertEqual(finished, [])
    }
}
