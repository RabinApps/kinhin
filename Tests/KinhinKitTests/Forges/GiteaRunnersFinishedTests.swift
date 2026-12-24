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

    func testTheVerdictOfTheCompletedJobOfAVMIsFoundByItsRunner() async throws {
        StubProtocol.handler = { request in
            guard request.url?.path.hasSuffix("/actions/jobs") == true else { return (404, Data(), [:]) }
            return Self.json(
                #"""
                {"total_count":4,"jobs":[
                 {"id":41,"name":"build","status":"completed","conclusion":"failure","runner_name":"vm-10"},
                 {"id":42,"name":"test","status":"completed","conclusion":"success","runner_name":"vm-1-r2"},
                 {"id":43,"name":"lint","status":"completed","conclusion":"success","runner_name":"vm-1"},
                 {"id":44,"name":"next","status":"in_progress","runner_name":"vm-1"}
                ]}
                """#)
        }
        let outcome = try await makeForge().jobOutcome(forVM: "vm-1")
        XCTAssertEqual(outcome?.result, .success, "the first completed job of vm-1 is the one that counts")
        let other = try await makeForge().jobOutcome(forVM: "vm-2")
        XCTAssertNil(other, "no completed job ran on vm-2")
    }

    func testAMultiRunnerVMMatchesItsOwnRunnersOnly() async throws {
        StubProtocol.handler = { request in
            guard request.url?.path.hasSuffix("/actions/jobs") == true else { return (404, Data(), [:]) }
            return Self.json(
                #"""
                {"total_count":1,"jobs":[
                 {"id":51,"name":"build","status":"completed","conclusion":"cancelled","runner_name":"vm-1-r1"}
                ]}
                """#)
        }
        let own = try await makeForge().jobOutcome(forVM: "vm-1")
        XCTAssertEqual(own?.result, .cancellation)
        let prefix = try await makeForge().jobOutcome(forVM: "vm-")
        XCTAssertNil(prefix, "a prefix that is not a whole VM name is no match")
    }

    func testAnErrorYieldsAnEmptySet() async {
        StubProtocol.handler = { _ in (500, Data(), [:]) }
        let finished = await makeForge().runnersReportedFinished(["kinhin-1"])
        XCTAssertEqual(finished, [])
    }
}
