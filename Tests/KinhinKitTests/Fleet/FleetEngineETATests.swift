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

    private func makeEngine(eta: KinhinConfig.EtaConfig) -> FleetEngine {
        var cfg = makeTestConfig()
        cfg.eta = eta
        return FleetEngine(
            config: cfg, github: FakeGitHub(), tart: FakeTart(),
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

    func testEtaRebuildReplacesHistoryAndMarksStoreBuilt() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))
        engine.etaClear()
        XCTAssertFalse(engine.etaStore.isBuilt)

        engine.etaRebuild()

        // The engine rebuilds from its captured job traces; with no finished
        // traces recorded, the rebuilt history is empty but built.
        XCTAssertTrue(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 0)
        let status = try await engine.etaStatus()
        XCTAssertTrue(status.storeBuilt)
        XCTAssertNil(status.queueClear)
    }

    func testEtaRebuildClearsStaleSamples() async throws {
        let engine = makeEngine(eta: makeConfig(minSamples: 1))
        engine.etaStore.write(record(duration: 60))

        engine.etaRebuild()

        XCTAssertTrue(engine.etaStore.isBuilt)
        XCTAssertEqual(engine.etaStore.sampleCount(), 0, "rebuild replaces the stored history")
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
