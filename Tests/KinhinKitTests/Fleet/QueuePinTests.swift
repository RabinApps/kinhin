import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// "Run next" pins: the wire shape, the scale-plan priority and the engine.
final class QueuePinTests: XCTestCase {
    // MARK: - Wire

    func testEntryRoundTripsThePinFields() throws {
        let entry = FleetJobsReport.Entry(
            name: "build", repo: "acme/web", forge: "github", position: 2, id: "github#7", pool: "tart", pinned: true)
        let data = try JSONEncoder().encode(entry)
        XCTAssertEqual(try JSONDecoder().decode(FleetJobsReport.Entry.self, from: data), entry)
    }

    func testEntryFromADaemonWithoutThePinFieldsStillDecodes() throws {
        let json = #"{"name":"build","forge":"github","position":1}"#
        let entry = try JSONDecoder().decode(FleetJobsReport.Entry.self, from: Data(json.utf8))
        XCTAssertNil(entry.id)
        XCTAssertNil(entry.pinned)
    }

    func testPinPayloadRoundTrips() throws {
        let data = try JSONEncoder().encode(Daemon.QueuedJobRequest(id: "github#7"))
        XCTAssertEqual(try JSONDecoder().decode(Daemon.QueuedJobRequest.self, from: data).id, "github#7")
        XCTAssertTrue(RPCMethod.pinQueuedJob.mutatesFleet)
        XCTAssertTrue(RPCMethod.unpinQueuedJob.mutatesFleet)
    }

    func testQueueKeyPrefersTheForgeJobID() {
        let withID = ForgeJob(
            name: "build", runnerName: nil, repository: "acme/web", correlation: JobCorrelation(jobID: "77"))
        XCTAssertEqual(withID.queueKey(account: "github"), "github#77")
        let without = ForgeJob(name: "build", runnerName: nil, repository: "acme/web")
        XCTAssertEqual(without.queueKey(account: "gitea"), "gitea/acme/web/build")
    }

    // MARK: - Scale plan

    func testPriorityPoolWinsOverTheLargerUnmetDemand() {
        let exists: (RuntimeID) -> Bool = { _ in true }
        XCTAssertEqual(
            ScalePlan.selectRuntime(
                unmet: [.tart: 1, .appleContainer: 5], active: [:], caps: [:], fallback: .tart, poolExists: exists,
                priority: [.tart]),
            .tart)
    }

    func testPriorityPoolAtItsCapFallsBackToTheNormalChoice() {
        let exists: (RuntimeID) -> Bool = { _ in true }
        XCTAssertEqual(
            ScalePlan.selectRuntime(
                unmet: [.tart: 1, .appleContainer: 5], active: [.tart: 2], caps: [.tart: 2], fallback: .tart,
                poolExists: exists, priority: [.tart]),
            .appleContainer, "a pin cannot exceed a runtime's capacity partition")
    }

    func testPriorityWithNoUnmetDemandChangesNothing() {
        let exists: (RuntimeID) -> Bool = { _ in true }
        XCTAssertEqual(
            ScalePlan.selectRuntime(
                unmet: [.appleContainer: 2], active: [:], caps: [:], fallback: .tart, poolExists: exists,
                priority: [.tart]),
            .appleContainer)
        XCTAssertEqual(
            ScalePlan.selectRuntime(
                unmet: [:], active: [:], caps: [:], fallback: .docker, poolExists: exists, priority: [.tart]),
            .docker)
    }

    // MARK: - Engine

    private func makeEngine(depth: Int, github: FakeGitHub) -> FleetEngine {
        github.queueDepth = depth
        github.queueRepos = ["acme/api", "acme/web"]
        var cfg = makeTestConfig()
        cfg.accounts = [AccountConfig(name: "github", forge: .github, scope: "acme")]
        return FleetEngine(
            config: cfg, github: github, tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(), host: testHost)
    }

    func testStatusListsTheQueuedJobs() async throws {
        let engine = makeEngine(depth: 3, github: FakeGitHub())
        try await engine.reconcileOnce()
        let status = await engine.status()
        XCTAssertEqual(status.queuedJobs?.count, 3)
        XCTAssertEqual(Set(status.queuedJobs?.map(\.forge) ?? []), ["github"])
        XCTAssertEqual(status.queuedJobs?.allSatisfy { $0.id != nil && $0.pool != nil }, true)
        XCTAssertEqual(status.queuedJobs?.contains(where: { $0.pinned == true }), false)
    }

    func testPinMovesTheJobToTheTopAndSurvivesThePass() async throws {
        let engine = makeEngine(depth: 3, github: FakeGitHub())
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        let target = try XCTUnwrap(listed?.last)

        try await engine.pinQueuedJob(id: try XCTUnwrap(target.id))
        var status = await engine.status()
        XCTAssertEqual(status.queuedJobs?.first?.id, target.id, "the pin shows at once, before the next poll")
        XCTAssertEqual(status.queuedJobs?.first?.pinned, true)

        try await engine.reconcileOnce()
        status = await engine.status()
        XCTAssertEqual(status.queuedJobs?.first?.id, target.id)
        XCTAssertEqual(status.queuedJobs?.filter { $0.pinned == true }.count, 1)
    }

    func testPinAcceptsAnUnambiguousPrefixAndRejectsAmbiguousOrUnknown() async throws {
        let engine = makeEngine(depth: 2, github: FakeGitHub())
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        XCTAssertEqual(listed?.count, 2)

        try await engine.pinQueuedJob(id: "github/acme/api")  // a prefix only job 0 matches
        let pinned = await engine.status().queuedJobs
        XCTAssertEqual(pinned?.first?.repo, "acme/api")
        XCTAssertEqual(pinned?.first?.pinned, true)
        // "github/" is a prefix of both jobs: ambiguous.
        do {
            try await engine.pinQueuedJob(id: "github/")
            XCTFail("an ambiguous prefix must not pin")
        } catch EngineError.unknownQueuedJob {
        }
        do {
            try await engine.pinQueuedJob(id: "nope")
            XCTFail("an unknown id must not pin")
        } catch EngineError.unknownQueuedJob {
        }
    }

    func testPinIsDroppedWhenTheJobLeavesTheQueue() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(depth: 3, github: github)
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        let target = try XCTUnwrap(listed?.last)
        try await engine.pinQueuedJob(id: try XCTUnwrap(target.id))

        github.queueDepth = 1  // the pinned job started or finished: only job 0 remains
        try await engine.reconcileOnce()
        XCTAssertTrue(engine.queuePins.withLock { $0.isEmpty }, "a pin lasts only while its job is queued")
        let after = await engine.status().queuedJobs
        XCTAssertEqual(after?.contains(where: { $0.pinned == true }), false)
    }

    func testPinSurvivesAnUnreadableQueue() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(depth: 2, github: github)
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        let target = try XCTUnwrap(listed?.first)
        try await engine.pinQueuedJob(id: try XCTUnwrap(target.id))

        github.failQueue = true  // an outage must not read as "the job started"
        try await engine.reconcileOnce()
        XCTAssertEqual(engine.queuePins.withLock { $0 }, [try XCTUnwrap(target.id)])
    }

    func testUnpinClearsThePinAndIsQuietWhenNothingIsPinned() async throws {
        let engine = makeEngine(depth: 2, github: FakeGitHub())
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        let target = try XCTUnwrap(listed?.first)
        try await engine.pinQueuedJob(id: try XCTUnwrap(target.id))
        try await engine.unpinQueuedJob(id: try XCTUnwrap(target.id))
        let after = await engine.status().queuedJobs
        XCTAssertEqual(after?.contains(where: { $0.pinned == true }), false)
        try await engine.unpinQueuedJob(id: "never-pinned")
    }

    // MARK: - Pin order

    func testPinsAreOrderedAndANewPinGoesLast() async throws {
        let engine = makeEngine(depth: 3, github: FakeGitHub())
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        let ids = try XCTUnwrap(listed?.compactMap(\.id))
        try await engine.pinQueuedJob(id: ids[2])
        try await engine.pinQueuedJob(id: ids[0])
        XCTAssertEqual(engine.queuePins.withLock { $0 }, [ids[2], ids[0]])
        let after = await engine.status().queuedJobs
        XCTAssertEqual(after?.prefix(2).compactMap(\.id), [ids[2], ids[0]], "pinned jobs list first, in pin order")
        try await engine.reconcileOnce()
        let again = await engine.status().queuedJobs
        XCTAssertEqual(again?.prefix(2).compactMap(\.id), [ids[2], ids[0]])
    }

    func testPinningAtAnIndexPlacesAndMovesAJob() async throws {
        let engine = makeEngine(depth: 3, github: FakeGitHub())
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        let ids = try XCTUnwrap(listed?.compactMap(\.id))
        try await engine.pinQueuedJob(id: ids[0])
        try await engine.pinQueuedJob(id: ids[1])
        try await engine.pinQueuedJob(id: ids[2], at: 0)  // a new pin placed first
        XCTAssertEqual(engine.queuePins.withLock { $0 }, [ids[2], ids[0], ids[1]])
        try await engine.pinQueuedJob(id: ids[2], at: 2)  // an existing pin moved to the end
        XCTAssertEqual(engine.queuePins.withLock { $0 }, [ids[0], ids[1], ids[2]])
        try await engine.pinQueuedJob(id: ids[1], at: 99)  // out of range clamps
        XCTAssertEqual(engine.queuePins.withLock { $0 }, [ids[0], ids[2], ids[1]])
        try await engine.pinQueuedJob(id: ids[0], at: -5)
        XCTAssertEqual(engine.queuePins.withLock { $0 }.first, ids[0])
    }

    func testUnpinningKeepsTheOthersInOrder() async throws {
        let engine = makeEngine(depth: 3, github: FakeGitHub())
        try await engine.reconcileOnce()
        let listed = await engine.status().queuedJobs
        let ids = try XCTUnwrap(listed?.compactMap(\.id))
        for id in ids { try await engine.pinQueuedJob(id: id) }
        try await engine.unpinQueuedJob(id: ids[1])
        XCTAssertEqual(engine.queuePins.withLock { $0 }, [ids[0], ids[2]])
    }

    func testThePlanServesPriorityRuntimesInPinOrder() {
        let exists: (RuntimeID) -> Bool = { _ in true }
        XCTAssertEqual(
            ScalePlan.selectRuntime(
                unmet: [.tart: 1, .docker: 1, .appleContainer: 9], active: [:], caps: [:], fallback: .tart,
                poolExists: exists, priority: [.docker, .tart]),
            .docker)
        XCTAssertEqual(
            ScalePlan.selectRuntime(
                unmet: [.tart: 1, .docker: 1, .appleContainer: 9], active: [:], caps: [:], fallback: .tart,
                poolExists: exists, priority: [.tart, .docker]),
            .tart)
        // The first pin's runtime is full or has no demand: the next pin's runtime goes.
        XCTAssertEqual(
            ScalePlan.selectRuntime(
                unmet: [.docker: 1, .appleContainer: 9], active: [:], caps: [:], fallback: .tart, poolExists: exists,
                priority: [.tart, .docker]),
            .docker)
    }

    func testAPinRequestCarriesItsPlaceAndAnOldOneDecodes() throws {
        let placed = try JSONEncoder().encode(Daemon.QueuedJobRequest(id: "github#7", index: 1))
        XCTAssertEqual(try JSONDecoder().decode(Daemon.QueuedJobRequest.self, from: placed).index, 1)
        let old = try JSONDecoder().decode(Daemon.QueuedJobRequest.self, from: Data(#"{"id":"github#7"}"#.utf8))
        XCTAssertNil(old.index)
    }
}
