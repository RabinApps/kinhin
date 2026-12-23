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

    func testEntryRoundTripsTheImageAndUnservableReason() throws {
        let entry = FleetJobsReport.Entry(
            name: "build", forge: "github", position: 1, id: "github#7", pool: "tart", pinned: true,
            image: "xcode", unservable: nil)
        let data = try JSONEncoder().encode(entry)
        XCTAssertEqual(try JSONDecoder().decode(FleetJobsReport.Entry.self, from: data), entry)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(json.contains(#""image":"xcode""#), json)
        XCTAssertFalse(json.contains("unservable"), "a servable job omits the reason, as older readers expect")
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

    /// Placeholders with no job id can share a name and repository while asking for different images; their keys
    /// must differ, and two jobs asking for the same labels must still share one.
    func testQueueKeyKeepsPlaceholdersThatAskForDifferentImagesApart() {
        let xcode = ForgeJob(
            name: "build", runnerName: nil, repository: "acme/web", labels: ["kinhin-xcode", "arm64"])
        let base = ForgeJob(name: "build", runnerName: nil, repository: "acme/web", labels: ["kinhin-large", "arm64"])
        let sameAsXcode = ForgeJob(
            name: "build", runnerName: nil, repository: "acme/web", labels: ["arm64", "kinhin-xcode"])
        XCTAssertNotEqual(xcode.queueKey(account: "github"), base.queueKey(account: "github"))
        XCTAssertEqual(xcode.queueKey(account: "github"), sameAsXcode.queueKey(account: "github"))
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

    // MARK: - Pinned image (Tart)

    /// Three queued Tart jobs: two on the base image, one for `xcode`. Without a pin the base image has more unmet
    /// demand and wins. A pinned `xcode` job must clone `xcode` anyway: the runtime priority alone is not enough.
    func testAPinnedImageClonesBeforeTheBiggerBaseImage() {
        var input = ScalePlan.Input(
            records: [], demand: ["github": [.tart: 3]], attached: ["github"], maxRunners: 4, capacityCap: 4,
            existingPools: [.tart], defaultRuntime: .tart)
        input.imageDemand = ["xcode": 1]
        input.priorityPools = [.tart]
        input.priorityImages = ["xcode"]
        let plan = ScalePlan.make(input)
        XCTAssertEqual(plan.slots.first?.runtime, .tart)
        XCTAssertEqual(plan.slots.first?.image, "xcode", "the pinned job's image, not the one with more demand")
    }

    func testAPinnedBaseImageBeatsALargerNamedImage() {
        var input = ScalePlan.Input(
            records: [], demand: ["github": [.tart: 3]], attached: ["github"], maxRunners: 4, capacityCap: 4,
            existingPools: [.tart], defaultRuntime: .tart)
        input.imageDemand = ["xcode": 2]
        input.priorityPools = [.tart]
        input.priorityImages = [""]
        let plan = ScalePlan.make(input)
        XCTAssertNil(plan.slots.first?.image, "the pinned job runs on the base image")
    }

    func testAPinnedImageWithNoUnmetDemandChangesNothing() {
        var input = ScalePlan.Input(
            records: [], demand: ["github": [.tart: 3]], attached: ["github"], maxRunners: 4, capacityCap: 4,
            existingPools: [.tart], defaultRuntime: .tart)
        input.imageDemand = ["xcode": 1]
        input.priorityPools = [.tart]
        input.priorityImages = ["macos-27"]  // no queued job on it
        let plan = ScalePlan.make(input)
        XCTAssertEqual(plan.slots.first?.image, nil, "the base image still has the most unmet demand")
    }

    /// A pinned job no configured image serves (and the base pool does not carry its labels) must start no VM and
    /// must not make its runtime the priority; it stays listed, marked unservable with the reason.
    func testAnUnservablePinDoesNotPrioritiseItsRuntimeAndIsReported() {
        let job = ForgeJob(
            name: "build", runnerName: nil, repository: "acme/web", labels: ["kinhin-xcode"],
            correlation: JobCorrelation(jobID: "7", enqueuedAt: Date(timeIntervalSince1970: 1)))
        var snapshot = FleetEngine.queueSnapshot(
            [(account: "github", jobs: [job])], runtime: { _ in .tart },
            image: { _, _ in "golden-gate-base" }, unservable: { _, _ in "no image provides kinhin-xcode" })
        let engine = FleetEngine(
            config: makeTestConfig(), github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost)
        engine.queuePins.withLock { $0 = ["github#7"] }
        let pools = engine.applyPins(to: &snapshot, failedForges: [])
        XCTAssertEqual(pools, [], "an unservable pin must not steer the scale plan to its runtime")
        XCTAssertEqual(snapshot.entries.first?.unservable, "no image provides kinhin-xcode")
        XCTAssertEqual(snapshot.entries.first?.image, "golden-gate-base")
        XCTAssertEqual(snapshot.entries.first?.pinned, true)
    }

    /// A pinned Tart job asking only for one of the base image's `image_labels` runs on the base image, as it does
    /// unpinned: the base runners register with those labels. `LabelMatch` does not pick the synthesized base entry
    /// (the job names only one of its two labels), so the check must count the labels its runners carry.
    func testAPinnedJobAskingForOneOfTheBaseImageLabelsIsServable() {
        var cfg = makeTestConfig()
        cfg.image = "xcode"
        cfg.imageLabels = ["xcode", "kinhin-xcode"]
        cfg.labels = ["self-hosted", "arm64", "kinhin-large", "kinhin-macos"]
        let routerState = Router.Snapshot.make(config: cfg, host: testHost)
        let job = ForgeJob(
            name: "release", runnerName: nil, repository: "RabinApps/kinhin", labels: ["kinhin-xcode"],
            correlation: JobCorrelation(jobID: "9", enqueuedAt: Date(timeIntervalSince1970: 1)))
        let account = "kinhin-docker"
        XCTAssertEqual(routerState.model.runtime(for: job), .tart)
        XCTAssertNil(
            FleetEngine.pinnedUnservableReason(
                job, account: account, routerState: routerState, pinned: [job.queueKey(account: account)]))
        let lost = ForgeJob(
            name: "lost", runnerName: nil, repository: "RabinApps/kinhin", labels: ["kinhin-nope"],
            correlation: JobCorrelation(jobID: "10", enqueuedAt: Date(timeIntervalSince1970: 2)))
        XCTAssertNotNil(
            FleetEngine.pinnedUnservableReason(
                lost, account: account, routerState: routerState, pinned: [lost.queueKey(account: account)]),
            "a label neither the pool nor the base image carries is still unservable")
    }

    /// The image each servable pinned Tart job needs, in pin order: "" for the base image.
    func testPinnedImagesFollowThePinOrderAndSkipUnservableJobs() {
        let xcode = ForgeJob(
            name: "xcode", runnerName: nil, repository: "acme/web", labels: ["kinhin-xcode"],
            correlation: JobCorrelation(jobID: "1", enqueuedAt: Date(timeIntervalSince1970: 1)))
        let generic = ForgeJob(
            name: "generic", runnerName: nil, repository: "acme/web", labels: ["self-hosted"],
            correlation: JobCorrelation(jobID: "2", enqueuedAt: Date(timeIntervalSince1970: 2)))
        let lost = ForgeJob(
            name: "lost", runnerName: nil, repository: "acme/web", labels: ["kinhin-nope"],
            correlation: JobCorrelation(jobID: "3", enqueuedAt: Date(timeIntervalSince1970: 3)))
        var snapshot = FleetEngine.queueSnapshot(
            [(account: "github", jobs: [xcode, generic, lost])], runtime: { _ in .tart },
            image: { _, job in job.labels?.contains("kinhin-xcode") == true ? "xcode" : "golden-gate-base" },
            unservable: { _, job in job.labels?.contains("kinhin-nope") == true ? "no image" : nil })
        let engine = FleetEngine(
            config: makeTestConfig(), github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost)
        engine.queuePins.withLock { $0 = ["github#3", "github#2", "github#1"] }
        _ = engine.applyPins(to: &snapshot, failedForges: [])
        XCTAssertEqual(
            engine.pinnedImages(of: snapshot, baseImage: "golden-gate-base"), ["", "xcode"],
            "the base image is spelled as the empty key the scale plan uses")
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

    // MARK: - Review fixes

    func testManyPinsPastTheCapKeepTheCapAndEveryRuntimeInPriority() async throws {
        let engine = makeEngine(depth: 0, github: FakeGitHub())
        let total = FleetStatus.queuedJobsLimit + 10
        let jobs = (0..<total).map { n in
            ForgeJob(
                name: "job \(n)", runnerName: nil, repository: "acme/api",
                correlation: JobCorrelation(jobID: "\(n)", enqueuedAt: Date(timeIntervalSince1970: Double(n))))
        }
        var snapshot = FleetEngine.queueSnapshot(
            [(account: "github", jobs: jobs)], runtime: { $0.name == "job \(total - 1)" ? .docker : .tart })
        // The oldest job is pinned first, the last (a different runtime, past the cap) second.
        engine.queuePins.withLock { $0 = ["github#0", "github#\(total - 1)"] }
        let pools = engine.applyPins(to: &snapshot, failedForges: [])
        XCTAssertEqual(pools, [.tart, .docker], "priority follows every pin, in order")
        XCTAssertLessThanOrEqual(snapshot.entries.count, FleetStatus.queuedJobsLimit)
        XCTAssertEqual(snapshot.entries.prefix(2).compactMap(\.id), ["github#0", "github#\(total - 1)"])
    }

    func testClearingAnExactIDLeavesAPinThatOnlySharesItsPrefix() throws {
        let pins = ["github#7", "github#77", "github#9"]
        XCTAssertEqual(try FleetEngine.pins(pins, clearing: "github#7"), ["github#77", "github#9"])
        XCTAssertEqual(try FleetEngine.pins(pins, clearing: "github#77"), ["github#7", "github#9"])
    }

    func testClearingAnUnpinnedQueuedJobNeverClearsAPinThatSharesItsPrefix() throws {
        // github#7 is queued but not pinned; github#77 is pinned. Clearing github#7 must leave github#77 alone.
        let pins = ["github#77"]
        XCTAssertEqual(
            try FleetEngine.pins(pins, clearing: "github#7", queuedIDs: ["github#7", "github#77"]), ["github#77"])
        // An id that is not a queued job is still a prefix lookup.
        XCTAssertEqual(try FleetEngine.pins(pins, clearing: "github#7", queuedIDs: ["github#77"]), [])
    }

    func testClearingByAUniquePrefixNoMatchAndBadIDs() throws {
        XCTAssertEqual(try FleetEngine.pins(["github#7", "gitea#9"], clearing: "gitea"), ["github#7"])
        XCTAssertEqual(try FleetEngine.pins(["github#7"], clearing: "nope"), ["github#7"], "nothing to clear is fine")
        XCTAssertThrowsError(try FleetEngine.pins(["github#7", "github#9"], clearing: "github#"), "ambiguous")
        XCTAssertThrowsError(try FleetEngine.pins(["github#7"], clearing: ""), "an empty id must not clear every pin")
    }

    func testAnEmptyIDNeverPinsTheOnlyQueuedJob() async throws {
        let engine = makeEngine(depth: 1, github: FakeGitHub())
        try await engine.reconcileOnce()
        do {
            try await engine.pinQueuedJob(id: "")
            XCTFail("an empty id is a prefix of every job")
        } catch EngineError.unknownQueuedJob {
        }
        do {
            try await engine.unpinQueuedJob(id: "")
            XCTFail("an empty id must not clear pins")
        } catch EngineError.unknownQueuedJob {
        }
    }

    func testClearingAPinRestoresFirstInFirstOutOrder() {
        func entry(_ n: Int) -> FleetJobsReport.Entry {
            FleetJobsReport.Entry(name: "job \(n)", forge: "github", position: n, id: "github#\(n)")
        }
        let queue = [entry(1), entry(2), entry(3)]
        let pinned = FleetEngine.reordered(queue, pinned: ["github#3"])
        XCTAssertEqual(pinned.map(\.id), ["github#3", "github#1", "github#2"])
        let cleared = FleetEngine.reordered(pinned, pinned: [])
        XCTAssertEqual(cleared.map(\.id), ["github#1", "github#2", "github#3"], "C, A, B must not stay")
        XCTAssertEqual(cleared.map(\.position), [1, 2, 3], "positions are untouched")
    }

    func testAPinnedJobPastTheDisplayCapStillListsFirstAndSetsPriority() async throws {
        let engine = makeEngine(depth: 0, github: FakeGitHub())
        let total = FleetStatus.queuedJobsLimit + 5
        let jobs = (0..<total).map { n in
            ForgeJob(
                name: "job \(n)", runnerName: nil, repository: "acme/api",
                correlation: JobCorrelation(jobID: "\(n)", enqueuedAt: Date(timeIntervalSince1970: Double(n))))
        }
        var snapshot = FleetEngine.queueSnapshot(
            [(account: "github", jobs: jobs)], runtime: { $0.name == "job \(total - 1)" ? .docker : .tart })
        XCTAssertEqual(snapshot.entries.count, FleetStatus.queuedJobsLimit)
        XCTAssertFalse(snapshot.entries.contains { $0.id == "github#\(total - 1)" }, "the last job is past the cap")

        engine.queuePins.withLock { $0 = ["github#\(total - 1)"] }
        let pools = engine.applyPins(to: &snapshot, failedForges: [])
        XCTAssertEqual(pools, [.docker], "its runtime still gets priority")
        XCTAssertEqual(snapshot.entries.first?.id, "github#\(total - 1)", "and it lists first")
        XCTAssertEqual(snapshot.entries.first?.pinned, true)
        XCTAssertEqual(snapshot.entries.count, FleetStatus.queuedJobsLimit, "the cap holds with the pin included")
        XCTAssertEqual(
            snapshot.entries.last?.id, "github#\(FleetStatus.queuedJobsLimit - 2)", "the cap trims an unpinned job")
        XCTAssertEqual(engine.queuePins.withLock { $0 }, ["github#\(total - 1)"], "the pin is kept")
    }
}
