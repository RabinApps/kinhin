import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The engine's ETA surface: `etaStatus` (store built vs not built, disabled,
/// and the queue-clear estimate), `etaClear`, and `etaRebuild`.
final class FleetEngineETATests: XCTestCase {
    private var etaFiles: [URL] {
        let base = Paths.appSupport.appendingPathComponent("eta.sqlite")
        return [
            base,
            URL(fileURLWithPath: base.path + "-wal"),
            URL(fileURLWithPath: base.path + "-shm"),
        ]
    }

    override func setUpWithError() throws {
        removeEtaFiles()
    }

    override func tearDownWithError() throws {
        removeEtaFiles()
    }

    private func removeEtaFiles() {
        for url in etaFiles { try? FileManager.default.removeItem(at: url) }
    }

    private func makeEngine(
        eta: KinhinConfig.EtaConfig, github: FakeGitHub = FakeGitHub(), config: KinhinConfig? = nil
    ) -> FleetEngine {
        var cfg = config ?? makeTestConfig()
        cfg.eta = eta
        return FleetEngine(
            config: cfg, github: github, tart: FakeTart(),
            store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            dependencies: .init(tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20)))
    }

    private func makeConfig(enabled: Bool = true, minSamples: Int = 1) -> KinhinConfig.EtaConfig {
        KinhinConfig.EtaConfig(enabled: enabled, lookbackDays: 30, maxSamples: 100, minSamples: minSamples)
    }

    private func record(
        duration: Double, runtime: String = "tart", outcome: JobOutcome.Result? = .success,
        capturedAt: Date = Date()
    ) -> TimingRecord {
        TimingRecord(
            capturedAt: capturedAt,
            job: TimingJob(id: UUID().uuidString, runID: "run-1", forge: "github", runtime: runtime),
            durationSeconds: duration,
            queueWaitSeconds: nil,
            outcome: outcome)
    }

    private func forgeJob(
        id: String = "job-1", runID: String = "run-1", duration: Double, completedAt: Date = Date()
    ) -> ForgeFinishedJob {
        let started = completedAt.addingTimeInterval(-duration)
        return ForgeFinishedJob(
            correlation: JobCorrelation(
                runID: runID, jobID: id, repository: "acme/widgets", enqueuedAt: started.addingTimeInterval(-5),
                startedAt: started, completedAt: completedAt),
            outcome: JobOutcome(
                result: .success, startedAt: started, completedAt: completedAt,
                steps: [
                    PipelineStep(name: "build", state: .succeeded, startedAt: started, finishedAt: completedAt)
                ]))
    }

    private func queuedEntry(_ index: Int, pool: String) -> FleetJobsReport.Entry {
        FleetJobsReport.Entry(name: "job-\(index)", forge: "github", pool: pool)
    }

    private func runningRecord(
        id: String = "kinhin-running-1", runtime: String = "tart", startedAt: Date? = nil
    ) -> VMRecord {
        var record = VMRecord(id: id, phase: .busy)
        record.runtime = runtime
        record.runningJobs = [RunningJobStamp(runner: id, job: "job-running", startedAt: startedAt)]
        return record
    }

    private func runtimeCapacity(_ engine: FleetEngine, _ runtime: RuntimeID) -> Int {
        engine.router.snapshot.jobCapacity(
            for: runtime, maxRunners: engine.config.maxRunners, capacityCap: engine.capacity.maxConcurrent,
            runnersPerVM: engine.effectiveRunnersPerVM)
    }

    // MARK: - etaStatus

    func testStatusWhenDisabledReportsOff() async throws {
        let engine = makeEngine(eta: makeConfig(enabled: false))
        engine.etaStore.write(record(duration: 60))

        let status = try await engine.etaStatus()

        XCTAssertFalse(status.enabled)
        XCTAssertFalse(status.storeBuilt)
        XCTAssertNil(status.queueClear)
    }

    func testStatusEnabledWithUnbuiltStore() async throws {
        let engine = makeEngine(eta: makeConfig())

        let status = try await engine.etaStatus()

        XCTAssertTrue(status.enabled)
        XCTAssertFalse(status.storeBuilt)
        XCTAssertNil(status.queueClear)
    }

    func testEtaStatusOnFreshStoreDoesNotThrowAndReportsStoreNotBuilt() async throws {
        let storeFile = Paths.appSupport.appendingPathComponent("eta.sqlite")
        XCTAssertFalse(FileManager.default.fileExists(atPath: storeFile.path), "the test starts from a new store path")

        let engine = makeEngine(eta: makeConfig())

        let status = try await engine.etaStatus()

        XCTAssertTrue(status.enabled)
        XCTAssertFalse(status.storeBuilt)
        XCTAssertNil(status.queueClear)
    }

    func testStatusAfterRestartReportsStoreBuiltWhenStoreHasSamples() async throws {
        let first = makeEngine(eta: makeConfig(minSamples: 1))
        first.etaStore.write(record(duration: 60))
        XCTAssertEqual(first.etaStore.sampleCount(), 1)

        // A new engine opens the existing SQLite store with persisted samples.
        let restarted = makeEngine(eta: makeConfig(minSamples: 1))
        await restarted.statusBox.modify { $0.queueDepth = 2 }

        let status = try await restarted.etaStatus()

        XCTAssertTrue(status.storeBuilt)
        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.samples, 1)
        XCTAssertNotNil(clear.estimatedClearSeconds)
    }

    func testStatusBuiltStoreWithoutEnoughSamplesHasNoQueueClearEstimate() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 2))
        engine.etaStore.write(record(duration: 60))

        let status = try await engine.etaStatus()

        XCTAssertTrue(status.storeBuilt)
        XCTAssertNil(status.queueClear)
    }

    func testStatusBuildsQueueClearEstimateFromSamplesAndQueue() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        await engine.statusBox.modify { $0.queueDepth = 4 }
        let capacity =
            min(engine.capacity.maxConcurrent, engine.config.maxRunners) * max(1, engine.config.runnersPerVM)

        let status = try await engine.etaStatus()

        XCTAssertTrue(status.storeBuilt)
        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.samples, 1)
        XCTAssertEqual(clear.typicalDurationSeconds ?? -1, 60, accuracy: 0.0001)
        XCTAssertEqual(clear.medianDurationSeconds ?? -1, 60, accuracy: 0.0001)
        XCTAssertEqual(clear.queueDepth, 4)
        XCTAssertEqual(clear.effectiveJobCapacity, capacity)
        XCTAssertEqual(
            clear.estimatedClearSeconds ?? -1, Double((4 + capacity - 1) / capacity) * 60, accuracy: 0.0001)
    }

    func testStatusWithEmptyQueueKeepsQueueClearButHasNoEstimate() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        await engine.statusBox.modify { $0.queueDepth = 0 }

        let status = try await engine.etaStatus()

        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.queueDepth, 0)
        XCTAssertNil(clear.estimatedClearSeconds)
    }

    func testRunningJobsAddRemainingWorkToQueueClearEstimate() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        let entries = (0..<4).map { queuedEntry($0, pool: "tart") }
        let records = [runningRecord(startedAt: nil)]
        await engine.statusBox.modify {
            $0.queueDepth = 4
            $0.queuedJobs = entries
            $0.records = records
        }

        let status = try await engine.etaStatus()

        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.queueDepth, 4)
        XCTAssertEqual(clear.estimatedClearSeconds ?? -1, 180, accuracy: 0.001)
    }

    func testStatusReportsPerQueuedJobEstimates() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        let entries = [
            FleetJobsReport.Entry(name: "job-0", forge: "github", id: "github#0", pool: "tart"),
            FleetJobsReport.Entry(name: "job-1", forge: "github", id: "github#1", pool: "tart"),
        ]
        await engine.statusBox.modify {
            $0.queueDepth = 2
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)
        let estimates = try XCTUnwrap(clear.jobEstimates)

        XCTAssertEqual(estimates.map(\.id), ["github#0", "github#1"])
        XCTAssertEqual(estimates[0].estimatedFinishSeconds ?? -1, 60, accuracy: 0.001)
        XCTAssertEqual(estimates[1].estimatedFinishSeconds ?? -1, 60, accuracy: 0.001)
        XCTAssertEqual(clear.estimatedClearSeconds ?? -1, 60, accuracy: 0.001)
    }

    func testQueuedJobEstimatesUseNextFreeSlot() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        let slots = runtimeCapacity(engine, .tart)
        let entries = (0..<3).map {
            FleetJobsReport.Entry(name: "job-\($0)", forge: "github", id: "github#\($0)", pool: "tart")
        }
        await engine.statusBox.modify {
            $0.queueDepth = 3
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()
        let estimates = try XCTUnwrap(status.queueClear?.jobEstimates)

        for (index, estimate) in estimates.enumerated() {
            let expected = Double(index / slots + 1) * 60
            XCTAssertEqual(estimate.estimatedFinishSeconds ?? -1, expected, accuracy: 0.001)
        }
        XCTAssertEqual(status.queueClear?.estimatedClearSeconds ?? -1, 120, accuracy: 0.001)
    }

    func testQueuedJobEstimateWaitsForRunningJobWhenNoSlotIsFree() async throws {
        var cfg = makeTestConfig()
        cfg.maxRunners = 1
        let engine = makeEngine(eta: makeConfig(minSamples: 1), config: cfg)
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        let entries = [
            FleetJobsReport.Entry(name: "job-0", forge: "github", id: "github#0", pool: "tart")
        ]
        let records = [runningRecord(startedAt: Date().addingTimeInterval(-30))]
        await engine.statusBox.modify {
            $0.queueDepth = 1
            $0.queuedJobs = entries
            $0.records = records
        }

        let status = try await engine.etaStatus()
        let estimate = try XCTUnwrap(status.queueClear?.jobEstimates?.first)

        XCTAssertEqual(estimate.estimatedFinishSeconds ?? -1, 90, accuracy: 1.0)
        XCTAssertEqual(status.queueClear?.estimatedClearSeconds ?? -1, 90, accuracy: 1.0)
    }

    func testStatusReportsRunningJobRemainingTime() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        let records = [
            runningRecord(id: "kinhin-running-1", runtime: "tart", startedAt: Date().addingTimeInterval(-30))
        ]
        await engine.statusBox.modify {
            $0.queueDepth = 0
            $0.records = records
        }

        let status = try await engine.etaStatus()
        let running = try XCTUnwrap(status.runningJobEstimates?.first)

        XCTAssertEqual(running.vm, "kinhin-running-1")
        XCTAssertEqual(running.runner, "kinhin-running-1")
        XCTAssertEqual(running.estimatedRemainingSeconds ?? -1, 30, accuracy: 1.0)
    }

    func testPipelineEstimatesJobsAndStepsFromHistory() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        let completed = Date()
        engine.etaStore.write(
            TimingRecord(
                capturedAt: completed,
                job: TimingJob(id: "job-1", runID: "run-1", forge: "github", runtime: "tart"),
                durationSeconds: 60, queueWaitSeconds: nil, outcome: .success,
                steps: [
                    TimingStep(
                        index: 0, name: "Build", startedAt: completed.addingTimeInterval(-60),
                        finishedAt: completed.addingTimeInterval(-40), durationSeconds: 20),
                    TimingStep(
                        index: 1, name: "Test", startedAt: completed.addingTimeInterval(-40), finishedAt: completed,
                        durationSeconds: 40),
                ]))
        let detail = PipelineDetail(
            forge: .github, title: "CI", state: .running,
            jobs: [
                PipelineJob(
                    id: "1", name: "build", state: .running, startedAt: completed.addingTimeInterval(-10),
                    steps: [
                        PipelineStep(name: "Build", state: .running, startedAt: completed.addingTimeInterval(-10)),
                        PipelineStep(name: "Test", state: .pending),
                        PipelineStep(name: "Unknown", state: .pending),
                    ], isCurrent: true)
            ], granularity: .step)

        let enriched = engine.estimatedPipelineDetail(detail, vmID: "kinhin-vm-1")
        let job = try XCTUnwrap(enriched.jobs.first)

        XCTAssertEqual(job.estimatedDurationSeconds ?? -1, 60, accuracy: 0.0001)
        XCTAssertEqual(job.steps[0].estimatedDurationSeconds ?? -1, 20, accuracy: 0.0001)
        XCTAssertEqual(job.steps[1].estimatedDurationSeconds ?? -1, 40, accuracy: 0.0001)
        XCTAssertNil(job.steps[2].estimatedDurationSeconds)
    }

    func testRunningJobCountsOnlyItsRemainingTime() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        let entries = (0..<4).map { queuedEntry($0, pool: "tart") }
        let records = [runningRecord(startedAt: Date().addingTimeInterval(-30))]
        await engine.statusBox.modify {
            $0.queueDepth = 4
            $0.queuedJobs = entries
            $0.records = records
        }

        let status = try await engine.etaStatus()

        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.estimatedClearSeconds ?? -1, 150, accuracy: 1.0)
    }

    func testRunningJobPastTypicalDurationAddsNoRemainingWork() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        let slots = runtimeCapacity(engine, .tart)
        let entries = (0..<4).map { queuedEntry($0, pool: "tart") }
        let records = [runningRecord(startedAt: Date().addingTimeInterval(-120))]
        await engine.statusBox.modify {
            $0.queueDepth = 4
            $0.queuedJobs = entries
            $0.records = records
        }

        let status = try await engine.etaStatus()

        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.estimatedClearSeconds ?? -1, Double((4 + slots - 1) / slots) * 60, accuracy: 0.001)
    }

    func testQueueClearUsesRuntimeSamplesAndCapacity() async throws {
        var cfg = makeTestConfig()
        cfg.maxRunners = 8
        cfg.container = .init(image: "c", cpus: 2, memoryGB: 4)
        cfg.runtimes = .init(defaultRuntime: .tart, budget: ["appleContainer": 0.5], routes: [])
        let engine = makeEngine(eta: makeConfig(minSamples: 1), config: cfg)
        let tartSlots = runtimeCapacity(engine, .tart)
        let containerSlots = runtimeCapacity(engine, .appleContainer)
        XCTAssertGreaterThan(tartSlots, 0)
        XCTAssertGreaterThan(containerSlots, 0)
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        engine.etaStore.write(record(duration: 600, runtime: "appleContainer"))
        let entries = [
            queuedEntry(0, pool: "tart"),
            queuedEntry(1, pool: "tart"),
            queuedEntry(2, pool: "appleContainer"),
        ]
        await engine.statusBox.modify {
            $0.queueDepth = 3
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()

        let clear = try XCTUnwrap(status.queueClear)
        let tartSeconds = Double((2 + tartSlots - 1) / tartSlots) * 60
        let containerSeconds = Double((1 + containerSlots - 1) / containerSlots) * 600
        XCTAssertEqual(clear.samples, 2)
        XCTAssertEqual(clear.typicalDurationSeconds ?? -1, 330, accuracy: 0.001)
        XCTAssertEqual(clear.estimatedClearSeconds ?? -1, max(tartSeconds, containerSeconds), accuracy: 0.001)
    }

    func testQueueClearFallsBackToOverallMeanWhenRuntimeHasTooFewSamples() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 2))
        let slots = runtimeCapacity(engine, .tart)
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        engine.etaStore.write(record(duration: 600, runtime: "appleContainer"))
        let entries = [
            queuedEntry(0, pool: "tart"),
            queuedEntry(1, pool: "tart"),
            queuedEntry(2, pool: "appleContainer"),
        ]
        await engine.statusBox.modify {
            $0.queueDepth = 3
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()

        let clear = try XCTUnwrap(status.queueClear)
        // appleContainer has only one sample (< minSamples), so it uses the overall mean (240s).
        let tartSeconds = Double((2 + slots - 1) / slots) * 60
        let containerSlots = runtimeCapacity(engine, .appleContainer)
        let containerSeconds = Double((1 + containerSlots - 1) / containerSlots) * 240
        XCTAssertEqual(clear.estimatedClearSeconds ?? -1, max(tartSeconds, containerSeconds), accuracy: 0.001)
    }

    // MARK: - Confidence

    func testStatusConfidenceIsHighWithTightRecentSamplesAndMatchingRuntime() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        for duration in [58.0, 60, 62, 64] {
            engine.etaStore.write(record(duration: duration))
        }
        let entries = [queuedEntry(0, pool: "tart"), queuedEntry(1, pool: "tart")]
        await engine.statusBox.modify {
            $0.queueDepth = 2
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)

        XCTAssertEqual(clear.confidence, .high)
    }

    func testStatusConfidenceIsLowWithWideSampleSpread() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        for duration in [10.0, 20, 100, 200] {
            engine.etaStore.write(record(duration: duration))
        }
        let entries = [queuedEntry(0, pool: "tart"), queuedEntry(1, pool: "tart")]
        await engine.statusBox.modify {
            $0.queueDepth = 2
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)

        XCTAssertEqual(clear.confidence, .low)
    }

    func testStatusConfidenceDropsWhenTheNewestSampleIsStale() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        let stale = Date().addingTimeInterval(-20 * 86400)
        for duration in [60.0, 61, 62, 63] {
            engine.etaStore.write(record(duration: duration, capturedAt: stale))
        }
        let entries = [queuedEntry(0, pool: "tart"), queuedEntry(1, pool: "tart")]
        await engine.statusBox.modify {
            $0.queueDepth = 2
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)

        XCTAssertEqual(clear.confidence, .low)
    }

    func testStatusConfidenceIsMediumWhenAQueuedRuntimeHasNoOwnSamples() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 2))
        for duration in [58.0, 60, 62, 64] {
            engine.etaStore.write(record(duration: duration, runtime: "tart"))
        }
        let entries = [queuedEntry(0, pool: "appleContainer"), queuedEntry(1, pool: "tart")]
        await engine.statusBox.modify {
            $0.queueDepth = 2
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()

        XCTAssertEqual(status.queueClear?.confidence, .medium)
    }

    func testStatusConfidenceIsLowWhenMostSamplesHaveUnknownRuntime() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60, runtime: "tart"))
        for duration in [60.0, 61, 62] {
            engine.etaStore.write(record(duration: duration, runtime: "bogus"))
        }
        let entries = [queuedEntry(0, pool: "tart"), queuedEntry(1, pool: "tart")]
        await engine.statusBox.modify {
            $0.queueDepth = 2
            $0.queuedJobs = entries
        }

        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)

        XCTAssertEqual(clear.confidence, .low)
    }

    func testStatusConfidenceIsMediumWhenQueuedJobsHaveUnknownRuntime() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        for duration in [58.0, 60, 62, 64] {
            engine.etaStore.write(record(duration: duration))
        }
        await engine.statusBox.modify { $0.queueDepth = 2 }

        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)

        XCTAssertEqual(clear.confidence, .medium)
    }

    // MARK: - Ingest

    func testFinishedJobRecordsTimingAndProducesQueueClearEstimate() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(eta: makeConfig(minSamples: 1), github: github)
        github.queueDepth = 1
        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .ready }
        let vm = await engine.status().records[0].id
        let t0 = Date()
        engine.noteJobCorrelation(
            vm: vm,
            JobCorrelation(
                runID: "7", jobID: "42", repository: "acme/widgets", enqueuedAt: t0, startedAt: t0 + 1))
        github.jobOutcomes[42] = JobOutcome(result: .success, startedAt: t0 + 1, completedAt: t0 + 61)

        await engine.noteJobFinished(id: vm)

        XCTAssertEqual(engine.finishedTimings.withLock { $0.first?.outcome }, .success)
        XCTAssertEqual(engine.etaStore.sampleCount(), 1)
        let sample = try XCTUnwrap(engine.etaStore.samples().first)
        XCTAssertEqual(sample.durationSeconds, 60, accuracy: 0.001)
        XCTAssertEqual(sample.queueWaitSeconds ?? -1, 1, accuracy: 0.001)
        await engine.statusBox.modify { $0.queueDepth = 3 }
        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.samples, 1)
        XCTAssertEqual(clear.typicalDurationSeconds ?? -1, 60, accuracy: 0.001)
        let capacity = clear.effectiveJobCapacity
        XCTAssertEqual(
            clear.estimatedClearSeconds ?? -1, Double((3 + capacity - 1) / capacity) * 60, accuracy: 0.001)
    }

    func testFailedFinishedJobKeepsOutcomeButIsExcludedFromEstimate() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(eta: makeConfig(minSamples: 1), github: github)
        github.queueDepth = 1
        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .ready }
        let vm = await engine.status().records[0].id
        let t0 = Date()
        engine.noteJobCorrelation(
            vm: vm,
            JobCorrelation(runID: "7", jobID: "44", repository: "acme/widgets", enqueuedAt: t0, startedAt: t0 + 1))
        github.jobOutcomes[44] = JobOutcome(result: .failure, startedAt: t0 + 1, completedAt: t0 + 3)

        await engine.noteJobFinished(id: vm)

        XCTAssertEqual(engine.finishedTimings.withLock { $0.first?.outcome }, .failure)
        XCTAssertEqual(engine.etaStore.sampleCount(), 0)
        await engine.statusBox.modify { $0.queueDepth = 3 }
        let status = try await engine.etaStatus()
        XCTAssertTrue(status.storeBuilt)
        XCTAssertNil(status.queueClear)
    }

    /// Telemetry is off in these engines. The guest names the outcome and the instance's trace is already dropped, as
    /// when its lifecycle ends during the delete.
    func testAGuestOutcomeWithADroppedTraceIsRecordedWithoutTelemetry() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(eta: makeConfig(), github: github)
        github.queueDepth = 1
        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .ready }
        let vm = await engine.status().records[0].id
        XCTAssertFalse(engine.telemetry.isEnabled)
        let trace = try XCTUnwrap(engine.jobTrace(for: vm))
        engine.endJobTrace(id: vm, result: "completed", error: nil)
        let t0 = Date()

        await engine.noteJobFinished(
            id: vm, trace: trace, outcome: JobOutcome(result: .success, startedAt: t0, completedAt: t0 + 45))

        XCTAssertEqual(github.jobOutcomeCalls, 0)
        XCTAssertEqual(engine.etaStore.samples().map(\.durationSeconds), [45])
    }

    /// A job that finished before any poll saw it keeps the identity it was assigned with, with telemetry off too.
    func testAnAssignedJobNeverSeenRunningIsRecordedWithItsID() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(eta: makeConfig(), github: github)
        github.queueDepth = 1
        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .ready }
        let vm = await engine.status().records[0].id
        let api = BuildkiteStacksStub()
        defer { StubProtocol.handler = nil }
        let jobID = BuildkiteStacksStub.id(44)
        api.jobs = [.init(id: jobID)]
        await engine.noteJobAssigned(id: vm, jobID: jobID, forge: api.forge(session: api.session()))?.value
        let t0 = Date()

        await engine.noteJobFinished(
            id: vm, outcome: JobOutcome(result: .success, startedAt: t0, completedAt: t0 + 12))

        XCTAssertEqual(engine.finishedTimings.withLock { $0.map(\.job.id) }, [jobID])
        XCTAssertEqual(engine.etaStore.samples().map(\.durationSeconds), [12])
    }

    func testEtaRebuildRestoresCapturedFinishedTimings() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(eta: makeConfig(minSamples: 1), github: github)
        github.queueDepth = 1
        try await engine.reconcileOnce()
        try await waitUntil(timeout: 10) { await engine.status().records.first?.phase == .ready }
        let vm = await engine.status().records[0].id
        let t0 = Date()
        engine.noteJobCorrelation(
            vm: vm,
            JobCorrelation(runID: "7", jobID: "43", repository: "acme/widgets", enqueuedAt: t0, startedAt: t0 + 1))
        github.jobOutcomes[43] = JobOutcome(result: .success, startedAt: t0 + 1, completedAt: t0 + 31)
        await engine.noteJobFinished(id: vm)
        engine.etaClear()
        XCTAssertFalse(engine.etaStore.isBuilt)

        let rebuilt = await engine.etaRebuild()
        XCTAssertTrue(rebuilt)

        XCTAssertTrue(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 1)
        XCTAssertEqual(engine.etaStore.samples().map(\.durationSeconds), [30])
    }

    // MARK: - etaClear

    func testEtaClearEmptiesHistoryAndMarksStoreNotBuilt() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        await engine.statusBox.modify { $0.queueDepth = 2 }
        let before = try await engine.etaStatus()
        XCTAssertTrue(before.storeBuilt)
        XCTAssertNotNil(before.queueClear)

        engine.etaClear()

        XCTAssertFalse(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 0)
        let after = try await engine.etaStatus()
        XCTAssertFalse(after.storeBuilt)
        XCTAssertNil(after.queueClear)
    }

    // MARK: - etaRebuild

    func testEtaRebuildRebuildsFromPersistedHistoryWithoutCapturedTimings() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))

        let rebuilt = await engine.etaRebuild()
        XCTAssertTrue(rebuilt)

        XCTAssertTrue(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 1, "persisted samples are kept")
        XCTAssertEqual(engine.etaStore.samples().map(\.durationSeconds), [60])
    }

    func testEtaRebuildAfterRestartRebuildsFromPersistedHistory() async throws {
        let first = makeEngine(eta: makeConfig(minSamples: 1))
        first.etaStore.write(record(duration: 60))
        XCTAssertEqual(first.etaStore.sampleCount(), 1)

        // A freshly built engine has no in-memory captured timings; the rows
        // are still on disk from the previous engine.
        let restarted = makeEngine(eta: makeConfig(minSamples: 1))
        XCTAssertTrue(restarted.finishedTimings.withLock { $0.isEmpty })

        let rebuilt = await restarted.etaRebuild()
        XCTAssertTrue(rebuilt, "persisted history is rebuilt after a restart")

        XCTAssertEqual(restarted.etaStore.sampleCount(), 1)
        XCTAssertEqual(restarted.etaStore.samples().map(\.durationSeconds), [60])
        await restarted.statusBox.modify { $0.queueDepth = 2 }
        let status = try await restarted.etaStatus()
        XCTAssertEqual(status.queueClear?.samples, 1)
        XCTAssertNotNil(status.queueClear?.estimatedClearSeconds)
    }

    func testEtaRebuildFetchesFinishedJobsFromForgeWhenHistoryIsEmpty() async throws {
        let github = FakeGitHub()
        let completed = Date()
        github.finishedJobsResult = [forgeJob(duration: 45, completedAt: completed)]
        let engine = makeEngine(eta: makeConfig(minSamples: 1), github: github)
        engine.etaStore.write(record(duration: 60))
        engine.etaClear()
        XCTAssertFalse(engine.etaStore.isBuilt)

        let rebuilt = await engine.etaRebuild()
        XCTAssertTrue(rebuilt)

        XCTAssertEqual(github.finishedJobsCalls, 1)
        let sample = try XCTUnwrap(engine.etaStore.samples().first)
        XCTAssertEqual(sample.durationSeconds, 45, accuracy: 0.0001)
        XCTAssertEqual(sample.queueWaitSeconds ?? -1, 5, accuracy: 0.0001)
        XCTAssertEqual(sample.runtime, "", "a forge does not report the runner's runtime")
        XCTAssertEqual(sample.capturedAt.timeIntervalSince1970, completed.timeIntervalSince1970, accuracy: 0.001)
    }

    func testEtaRebuildMergesPersistedAndForgeHistoryAndDeduplicatesJobs() async throws {
        let github = FakeGitHub()
        let engine = makeEngine(eta: makeConfig(minSamples: 1), github: github)
        let captured = Date()
        engine.etaStore.write(
            TimingRecord(
                capturedAt: captured,
                job: TimingJob(id: "job-1", runID: "run-1", forge: "github", runtime: "tart"),
                durationSeconds: 60, queueWaitSeconds: nil, outcome: .success))
        github.finishedJobsResult = [
            forgeJob(id: "job-1", runID: "run-1", duration: 30, completedAt: captured),
            forgeJob(id: "job-2", runID: "run-1", duration: 40, completedAt: captured.addingTimeInterval(-10)),
        ]

        let rebuilt = await engine.etaRebuild()
        XCTAssertTrue(rebuilt)

        let samples = engine.etaStore.samples().sorted { $0.durationSeconds < $1.durationSeconds }
        XCTAssertEqual(samples.map(\.durationSeconds), [40, 60])
        XCTAssertEqual(samples.last?.runtime, "tart", "the persisted record wins over the forge copy")
    }

    func testEtaRebuildKeepsPersistedHistoryWhenForgeReadFails() async throws {
        let github = FakeGitHub()
        github.finishedJobsError = .unauthorized
        let engine = makeEngine(eta: makeConfig(minSamples: 1), github: github)
        engine.etaStore.write(record(duration: 60))

        let rebuilt = await engine.etaRebuild()
        XCTAssertTrue(rebuilt)

        XCTAssertEqual(engine.etaStore.sampleCount(), 1)
        XCTAssertEqual(engine.etaStore.samples().map(\.durationSeconds), [60])
    }

    func testEtaRebuildKeepsClearedStoreEmptyWhenNoTimingsCaptured() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        engine.etaClear()
        XCTAssertFalse(engine.etaStore.isBuilt)

        let rebuilt = await engine.etaRebuild()
        XCTAssertFalse(rebuilt)

        XCTAssertFalse(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 0)
        let status = try await engine.etaStatus()
        XCTAssertFalse(status.storeBuilt)
        XCTAssertNil(status.queueClear)
    }

    func testClearAndRebuildAreNoOpsWhenDisabled() async throws {
        let engine = makeEngine(eta: makeConfig(enabled: false))
        engine.etaStore.write(record(duration: 60))

        engine.etaClear()
        XCTAssertFalse(engine.etaStore.isBuilt)
        let rebuilt = await engine.etaRebuild()
        XCTAssertFalse(rebuilt)
        XCTAssertFalse(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 0)
    }
}
