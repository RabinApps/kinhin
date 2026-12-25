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

    private func makeEngine(eta: KinhinConfig.EtaConfig, github: FakeGitHub = FakeGitHub()) -> FleetEngine {
        var cfg = makeTestConfig()
        cfg.eta = eta
        return FleetEngine(
            config: cfg, github: github, tart: FakeTart(),
            store: makeTestStore(), ssh: FakeSSH(), host: testHost,
            dependencies: .init(tokenLoader: { _, _ in "test-token" }, exitWatchInterval: .milliseconds(20)))
    }

    private func makeConfig(enabled: Bool = true, minSamples: Int = 1) -> KinhinConfig.EtaConfig {
        KinhinConfig.EtaConfig(enabled: enabled, lookbackDays: 30, maxSamples: 100, minSamples: minSamples)
    }

    private func record(duration: Double) -> TimingRecord {
        TimingRecord(
            job: TimingJob(id: UUID().uuidString, runID: "run-1", forge: "github", runtime: "tart"),
            durationSeconds: duration,
            queueWaitSeconds: nil)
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
        XCTAssertEqual(clear.estimatedClearSeconds ?? -1, 4 * 60 / Double(capacity), accuracy: 0.0001)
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

        XCTAssertEqual(engine.etaStore.sampleCount(), 1)
        let sample = try XCTUnwrap(engine.etaStore.samples().first)
        XCTAssertEqual(sample.durationSeconds, 60, accuracy: 0.001)
        XCTAssertEqual(sample.queueWaitSeconds ?? -1, 1, accuracy: 0.001)
        await engine.statusBox.modify { $0.queueDepth = 3 }
        let status = try await engine.etaStatus()
        let clear = try XCTUnwrap(status.queueClear)
        XCTAssertEqual(clear.samples, 1)
        XCTAssertEqual(clear.typicalDurationSeconds ?? -1, 60, accuracy: 0.001)
        XCTAssertEqual(
            clear.estimatedClearSeconds ?? -1, 3 * 60 / Double(clear.effectiveJobCapacity), accuracy: 0.001)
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

        engine.etaRebuild()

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

    func testEtaRebuildWithoutCapturedTimingsKeepsStoredSamples() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))

        engine.etaRebuild()

        XCTAssertTrue(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 1, "rebuild must not clear stored samples")
        XCTAssertEqual(engine.etaStore.samples().map(\.durationSeconds), [60])
    }

    func testEtaRebuildAfterRestartKeepsStoredSamples() async throws {
        let first = makeEngine(eta: makeConfig(minSamples: 1))
        first.etaStore.write(record(duration: 60))
        XCTAssertEqual(first.etaStore.sampleCount(), 1)

        // A freshly built engine has no in-memory captured timings; the rows
        // are still on disk from the previous engine.
        let restarted = makeEngine(eta: makeConfig(minSamples: 1))
        XCTAssertTrue(restarted.finishedTimings.withLock { $0.isEmpty })

        restarted.etaRebuild()

        XCTAssertEqual(restarted.etaStore.sampleCount(), 1)
        XCTAssertEqual(restarted.etaStore.samples().map(\.durationSeconds), [60])
        await restarted.statusBox.modify { $0.queueDepth = 2 }
        let status = try await restarted.etaStatus()
        XCTAssertEqual(status.queueClear?.samples, 1)
        XCTAssertNotNil(status.queueClear?.estimatedClearSeconds)
    }

    func testEtaRebuildKeepsClearedStoreEmptyWhenNoTimingsCaptured() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        engine.etaClear()
        XCTAssertFalse(engine.etaStore.isBuilt)

        engine.etaRebuild()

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
        engine.etaRebuild()
        XCTAssertFalse(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 0)
    }
}
