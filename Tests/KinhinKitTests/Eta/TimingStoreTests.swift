import Foundation
import XCTest

@testable import KinhinKit

/// The ETA timing store: finished-job samples persisted in SQLite, with a
/// built flag the daemon's `eta_status` reports.
final class TimingStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-eta-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore(
        enabled: Bool = true, lookbackDays: Int = 30, maxSamples: Int = 100, minSamples: Int = 2
    ) -> TimingStore {
        TimingStore(
            storeURL: directory.appendingPathComponent("eta.sqlite"),
            config: KinhinConfig.EtaConfig(
                enabled: enabled, lookbackDays: lookbackDays, maxSamples: maxSamples, minSamples: minSamples))
    }

    private func record(duration: Double, runtime: String = "tart", capturedAt: Date = Date()) -> TimingRecord {
        TimingRecord(
            capturedAt: capturedAt,
            job: TimingJob(id: UUID().uuidString, runID: "run-1", forge: "github", runtime: runtime),
            durationSeconds: duration,
            queueWaitSeconds: nil)
    }

    // MARK: - Fresh store

    func testFreshStoreAtNewPathStartsNotBuiltAndEmpty() {
        let store = makeStore()

        XCTAssertFalse(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 0)
        XCTAssertTrue(store.samples().isEmpty)
        XCTAssertNil(store.typicalDuration())
    }

    func testReopeningStoreWithSamplesStartsBuilt() {
        let first = makeStore()
        first.write(record(duration: 100))

        let reopened = makeStore()

        XCTAssertTrue(reopened.isBuilt)
        XCTAssertEqual(reopened.sampleCount(), 1)
    }

    // MARK: - Write

    func testWriteMarksStoreBuiltAndKeepsSample() {
        let store = makeStore()
        XCTAssertFalse(store.isBuilt)

        store.write(record(duration: 100, runtime: "tart"))

        XCTAssertTrue(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 1)
        XCTAssertEqual(store.sampleCount(runtime: "tart"), 1)
        XCTAssertEqual(store.sampleCount(runtime: "docker"), 0)
        XCTAssertEqual(store.samples().map(\.durationSeconds), [100])
        let typical = store.typicalDuration()
        XCTAssertEqual(typical?.mean ?? -1, 100, accuracy: 0.0001)
        XCTAssertEqual(typical?.median ?? -1, 100, accuracy: 0.0001)
    }

    func testWriteIgnoresRecordsOutsideTheLookbackWindow() {
        let store = makeStore(lookbackDays: 1)
        let stale = Date().addingTimeInterval(-3 * 86400)

        store.write(record(duration: 100, capturedAt: stale))

        XCTAssertFalse(store.isBuilt, "a stale record is dropped before the store is built")
        XCTAssertEqual(store.sampleCount(), 0)
    }

    func testDisabledStoreCreatesNoFile() {
        _ = makeStore(enabled: false)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), [])
    }

    func testDisabledStoreIgnoresWriteClearAndRebuild() {
        let store = makeStore(enabled: false)
        store.write(record(duration: 100))
        XCTAssertFalse(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 0)
        XCTAssertTrue(store.samples().isEmpty)
        XCTAssertNil(store.typicalDuration())

        store.rebuild(from: [record(duration: 50)])
        XCTAssertFalse(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 0)

        store.write(record(duration: 100))
        store.clear()
        XCTAssertFalse(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 0)
    }

    // MARK: - Statistics

    func testTypicalDurationComputesMeanAndMedian() {
        let store = makeStore()
        for duration in [10.0, 20.0, 60.0, 30.0] {
            store.write(record(duration: duration))
        }
        let typical = store.typicalDuration()
        XCTAssertEqual(typical?.mean ?? -1, 30, accuracy: 0.0001)
        XCTAssertEqual(typical?.median ?? -1, 25, accuracy: 0.0001)
    }

    // MARK: - Max samples

    func testWriteKeepsOnlyTheNewestMaxSamples() {
        let store = makeStore(maxSamples: 3)
        let base = Date()
        for i in 0..<5 {
            store.write(record(duration: Double(i + 1), capturedAt: base.addingTimeInterval(Double(i))))
        }

        XCTAssertEqual(store.sampleCount(), 3)
        XCTAssertEqual(store.samples().map(\.durationSeconds).sorted(), [3, 4, 5])
    }

    func testRebuildKeepsOnlyTheNewestMaxSamples() {
        let store = makeStore(maxSamples: 3)
        let base = Date()
        let records = (0..<5).map { i in
            record(duration: Double(i + 1), capturedAt: base.addingTimeInterval(Double(i)))
        }

        store.rebuild(from: records)

        XCTAssertEqual(store.sampleCount(), 3)
        XCTAssertEqual(store.samples().map(\.durationSeconds).sorted(), [3, 4, 5])
    }

    // MARK: - Clear

    func testClearEmptiesSamplesAndMarksStoreNotBuilt() {
        let store = makeStore()
        store.write(record(duration: 100))
        store.write(record(duration: 200))
        XCTAssertTrue(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 2)

        store.clear()

        XCTAssertFalse(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 0)
        XCTAssertTrue(store.samples().isEmpty)
        XCTAssertNil(store.typicalDuration())
    }

    // MARK: - Rebuild

    func testRebuildReplacesHistoryAndKeepsOnlyRecordsInLookback() {
        let store = makeStore(lookbackDays: 30)
        store.write(record(duration: 100))

        let stale = record(duration: 999, capturedAt: Date().addingTimeInterval(-60 * 86400))
        store.rebuild(from: [record(duration: 30), stale])

        XCTAssertTrue(store.isBuilt)
        XCTAssertEqual(store.sampleCount(), 1)
        XCTAssertEqual(store.samples().map(\.durationSeconds), [30])
        XCTAssertEqual(store.typicalDuration()?.mean ?? -1, 30, accuracy: 0.0001)
    }
}
