import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A `strict` runner's credential: a job reserved through the Stacks API and a token good for it alone.
final class BuildkiteAcquisitionTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private let id = BuildkiteStacksStub.id

    func testARunnerGetsAReservedJobAndItsTokenWithTheClusterTokenStayingHere() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1))]
        let forge = api.forge(session: api.session(), account: "ci")

        let acquisition = try await forge.acquireJob(runnerName: "kinhin-1", labels: nil)

        XCTAssertEqual(acquisition, JobAcquisition(jobID: id(1), token: "bkjat_\(id(1))"))
        let register = try XCTUnwrap(api.requests("/stacks/register").first)
        XCTAssertEqual(register.method, "POST")
        XCTAssertEqual(
            register.body,
            #"{"key":"kinhin-ci-mini-local-kinhin","metadata":{},"queue_key":"kinhin","type":"custom"}"#)
        let reserve = try XCTUnwrap(api.requests("/batch-reserve").first)
        XCTAssertEqual(reserve.method, "PUT")
        XCTAssertEqual(reserve.path, "/v3/stacks/kinhin-ci-mini-local-kinhin/scheduled-jobs/batch-reserve")
        XCTAssertEqual(reserve.body, #"{"job_uuids":["\#(id(1))"],"reservation_expiry_seconds":300}"#)
        let issue = try XCTUnwrap(api.requests("/job-acquisition-tokens").first)
        XCTAssertEqual(issue.body, #"{"job_uuids":["\#(id(1))"],"token_lifetime_seconds":300}"#)
        XCTAssertEqual(Set(api.requests.map(\.authorization)), ["Token bkct-cluster"])
    }

    func testAReservedJobsIdentityIsReadWhileItIsStillListed() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1))]
        let forge = api.forge(session: api.session())
        _ = try await forge.acquireJob(runnerName: "kinhin-1", labels: nil)

        let found = try await forge.correlation(ofJob: id(1))
        XCTAssertEqual(found?.jobID, id(1))
        XCTAssertEqual(found?.runID, "1")
        XCTAssertEqual(found?.repository, "app")
        let missing = try await forge.correlation(ofJob: id(9))
        XCTAssertNil(missing)
    }

    func testTwoRunnersNeverShareAJobAndTheThirdFindsNone() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1)), .init(id: id(2), priority: 5)]
        let forge = api.forge(session: api.session())

        async let first = forge.acquireJob(runnerName: "kinhin-1", labels: nil)
        async let second = forge.acquireJob(runnerName: "kinhin-2", labels: nil)
        let taken = try await [first?.jobID, second?.jobID]

        XCTAssertEqual(Set(taken), [id(1), id(2)])
        let third = try await forge.acquireJob(runnerName: "kinhin-3", labels: nil)
        XCTAssertNil(third)
    }

    func testOnlyJobsTheRunnersTagsSatisfyAreReserved() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [
            .init(id: id(1), rules: ["queue=kinhin", "os=linux"]),
            .init(id: id(2), rules: ["queue=kinhin", "kinhin-runtime=docker"]),
            .init(id: "1; rm -rf /"),
        ]
        let forge = api.forge(session: api.session())

        let plain = try await forge.acquireJob(runnerName: "kinhin-1", labels: nil)
        XCTAssertNil(plain)
        let docker = try await forge.acquireJob(runnerName: "kinhin-2", labels: ["kinhin-docker"])
        XCTAssertEqual(docker?.jobID, id(2))
    }

    func testAJobThatCannotBeReservedOrGetsNoTokenIsPassedOver() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1), priority: 2), .init(id: id(2), priority: 1), .init(id: id(3))]
        api.notReserved = [id(1)]
        api.notIssued = [id(2)]
        let forge = api.forge(session: api.session())

        let acquisition = try await forge.acquireJob(runnerName: "kinhin-1", labels: nil)

        XCTAssertEqual(acquisition?.jobID, id(3))
    }

    func testAPausedQueueGivesNoJob() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1))]
        api.paused = true
        let acquisition = try await api.forge(session: api.session()).acquireJob(runnerName: "kinhin-1", labels: nil)
        XCTAssertNil(acquisition)
        XCTAssertTrue(api.requests("/batch-reserve").isEmpty)
    }

    /// Until its runner has it, a reserved job still waits: otherwise the instance for it looks surplus.
    func testAReservedJobStaysDemandOnlyForTheForgeThatHoldsIt() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1))]
        let session = api.session()
        let holder = api.forge(session: session)
        _ = try await holder.acquireJob(runnerName: "kinhin-1", labels: nil)

        let held = try await holder.queuedJobs()
        XCTAssertEqual(held.compactMap { $0.correlation?.jobID }, [id(1)])
        let other = try await api.forge(session: session).queuedJobs()
        XCTAssertTrue(other.isEmpty, "\(other)")
    }

    func testARunnerIsReportedFinishedOnceItsJobEnded() async throws {
        let api = BuildkiteStacksStub()
        api.jobs = [.init(id: id(1))]
        let forge = api.forge(session: api.session())
        _ = try await forge.acquireJob(runnerName: "kinhin-1", labels: nil)

        api.states = [id(1): "running"]
        var finished = await forge.runnersReportedFinished(["kinhin-1"])
        XCTAssertTrue(finished.isEmpty)
        api.states = [id(1): "finished"]
        finished = await forge.runnersReportedFinished(["kinhin-1", "kinhin-2"])
        XCTAssertEqual(finished, ["kinhin-1"])
    }
}
