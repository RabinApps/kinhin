import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// An organization's runner reads idle between the reports of a quiet job; it must still count as busy.
final class GiteaOrgBusyTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    /// One online runner that reads idle; `jobs` is the body of the job list, or nil for a server without one.
    private func forge(jobs: String?, forge: ForgeID = .gitea, settle: IdleSettle = IdleSettle()) -> GiteaForge {
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/runners") {
                return (200, Data(#"{"total_count":1,"runners":[{"id":1,"name":"r1","status":"online"}]}"#.utf8), [:])
            }
            if path.hasSuffix("/jobs"), let jobs { return (200, Data(jobs.utf8), [:]) }
            return (404, Data(), [:])
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let credentials = GiteaCredentials(token: "t", scope: "acme", instance: "https://forge.example", forge: forge)
        return GiteaForge(
            credentials: ForgeCredentials(forge: forge, token: "t", scope: "acme", instance: "https://forge.example"),
            labels: [], client: GiteaClient(credentials: credentials, session: URLSession(configuration: config)),
            registrationToken: "r", idleSettle: settle)
    }

    func testTheRunnerOfAJobInProgressIsBusy() async throws {
        let running = forge(jobs: #"{"total_count":1,"jobs":[{"status":"in_progress","runner_name":"r1"}]}"#)
        let runners = try await running.runners()
        XCTAssertEqual(runners.map(\.busy), [true])
    }

    func testWithNoJobInProgressTheRunnerIsIdle() async throws {
        let quiet = forge(jobs: #"{"total_count":0,"jobs":[]}"#)
        let runners = try await quiet.runners()
        XCTAssertEqual(runners.map(\.busy), [false])
    }

    func testWithNoJobListARunnerSeenBusyIsHeldForAWhile() async throws {
        for server in [ForgeID.gitea, .forgejo] {
            let settle = IdleSettle(afterBusy: .milliseconds(200), confirm: .zero)
            let forge = forge(jobs: nil, forge: server, settle: settle)
            _ = settle.isBusy(1, reads: true, online: true)
            let first = try await forge.runners()
            XCTAssertEqual(first.map(\.busy), [true], server.rawValue)
            try await Task.sleep(for: .milliseconds(300))
            let later = try await forge.runners()
            XCTAssertEqual(later.map(\.busy), [false], server.rawValue)
        }
    }

    /// The moment after a runner takes a job, however long it had been waiting.
    func testAnIdleReadingIsConfirmedByASecondOne() async throws {
        let listings = Locked(0)
        let forge = forge(jobs: nil, settle: IdleSettle(confirm: .zero))
        StubProtocol.handler = { request in
            guard request.url?.path.hasSuffix("/runners") == true else { return (404, Data(), [:]) }
            let busy = listings.withLock { count in
                count += 1
                return count > 1
            }
            let body = #"{"total_count":1,"runners":[{"id":1,"name":"r1","status":"online","busy":\#(busy)}]}"#
            return (200, Data(body.utf8), [:])
        }
        let runners = try await forge.runners()
        XCTAssertEqual(runners.map(\.busy), [true])
    }

    func testARunnerIsHeldOnlyAfterABusyReading() {
        let settle = IdleSettle(afterBusy: .seconds(15))
        let start = ContinuousClock.now
        XCTAssertFalse(settle.isBusy(1, reads: false, online: true, now: start), "never seen busy")
        XCTAssertTrue(settle.isBusy(1, reads: true, online: true, now: start))
        XCTAssertTrue(settle.isBusy(1, reads: false, online: true, now: start + .seconds(9)))
        // A busy read starts the wait over.
        XCTAssertTrue(settle.isBusy(1, reads: true, online: true, now: start + .seconds(20)))
        XCTAssertTrue(settle.isBusy(1, reads: false, online: true, now: start + .seconds(30)))
        XCTAssertFalse(settle.isBusy(1, reads: false, online: true, now: start + .seconds(45)))
        XCTAssertFalse(settle.isBusy(2, reads: false, online: false, now: start))
        settle.forget(allBut: [2])
        XCTAssertFalse(settle.isBusy(1, reads: false, online: true, now: start + .seconds(46)))
    }
}
