import Foundation
import XCTest

@testable import KinhinKit

#if canImport(SQLite3)
    import SQLite3
#else
    import CSQLite
#endif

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

    private func record(
        duration: Double, runtime: String = "tart", capturedAt: Date = Date(),
        outcome: JobOutcome.Result? = .success
    ) -> TimingRecord {
        TimingRecord(
            capturedAt: capturedAt,
            job: TimingJob(id: UUID().uuidString, runID: "run-1", forge: "github", runtime: runtime),
            durationSeconds: duration,
            queueWaitSeconds: nil,
            outcome: outcome)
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

    func testSamplesExcludeFailedCancelledTimedOutAndSkippedJobs() {
        let store = makeStore()
        store.write(record(duration: 60, outcome: .success))
        store.write(record(duration: 80, outcome: .success))
        store.write(record(duration: 1, outcome: .failure))
        store.write(record(duration: 2, outcome: .cancellation))
        store.write(record(duration: 3, outcome: .timeout))
        store.write(record(duration: 4, outcome: .skip))

        XCTAssertEqual(store.sampleCount(), 2)
        XCTAssertEqual(store.samples().map(\.durationSeconds).sorted(), [60, 80])
        let typical = store.typicalDuration()
        XCTAssertEqual(typical?.mean ?? -1, 70, accuracy: 0.0001)
        XCTAssertEqual(typical?.median ?? -1, 70, accuracy: 0.0001)
    }

    func testSamplesWithoutKnownOutcomeStillCount() {
        let store = makeStore()
        store.write(record(duration: 60, outcome: nil))
        store.write(record(duration: 100, outcome: .success))

        XCTAssertEqual(store.sampleCount(), 2)
        XCTAssertEqual(store.samples().map(\.durationSeconds).sorted(), [60, 100])
        XCTAssertEqual(store.typicalDuration()?.mean ?? -1, 80, accuracy: 0.0001)
    }

    func testOutcomeFilterPersistsAcrossReopen() {
        let first = makeStore()
        first.write(record(duration: 60, outcome: .success))
        first.write(record(duration: 1, outcome: .failure))

        let reopened = makeStore()

        XCTAssertEqual(reopened.sampleCount(), 1)
        XCTAssertEqual(reopened.samples().map(\.durationSeconds), [60])
        XCTAssertEqual(reopened.typicalDuration()?.mean ?? -1, 60, accuracy: 0.0001)
    }

    func testLegacyStoreWithoutOutcomeColumnMigratesAndKeepsSamples() throws {
        let url = directory.appendingPathComponent("eta.sqlite")
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &handle), SQLITE_OK)
        let db = try XCTUnwrap(handle)
        defer { sqlite3_close(db) }
        let sql = """
            CREATE TABLE job_timings (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                captured_at REAL NOT NULL,
                job_id TEXT,
                run_id TEXT,
                forge TEXT NOT NULL,
                runtime TEXT NOT NULL,
                duration_seconds REAL,
                queue_wait_seconds REAL
            );
            INSERT INTO job_timings
                (captured_at, job_id, run_id, forge, runtime, duration_seconds, queue_wait_seconds)
            VALUES (CAST(strftime('%s', 'now') AS REAL), 'job-1', 'run-1', 'github', 'tart', 42, NULL);
            """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)

        let store = makeStore()

        XCTAssertEqual(store.sampleCount(), 1)
        XCTAssertEqual(store.samples().map(\.durationSeconds), [42])
        store.write(record(duration: 1, outcome: .failure))
        XCTAssertEqual(store.sampleCount(), 1)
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

    func testRebuildExcludesNonSuccessfulOutcomes() {
        let store = makeStore()
        store.rebuild(from: [
            record(duration: 30, outcome: .success),
            record(duration: 1, outcome: .failure),
            record(duration: 2, outcome: .cancellation),
            record(duration: 3, outcome: .skip),
            record(duration: 40, outcome: nil),
        ])

        XCTAssertEqual(store.sampleCount(), 2)
        XCTAssertEqual(store.samples().map(\.durationSeconds).sorted(), [30, 40])
        XCTAssertEqual(store.typicalDuration()?.mean ?? -1, 35, accuracy: 0.0001)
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

    // MARK: - Persisted records

    func testAllRecordsReturnsJobsAndStepsIncludingFailedJobs() throws {
        let store = makeStore()
        let completed = Date()
        let started = completed.addingTimeInterval(-60)
        let successful = TimingRecord(
            capturedAt: completed,
            job: TimingJob(id: "job-7", runID: "run-9", forge: "github", runtime: "tart"),
            durationSeconds: 60, queueWaitSeconds: 5, outcome: .success,
            steps: [
                TimingStep(index: 0, name: "build", startedAt: started, finishedAt: completed, durationSeconds: 12)
            ])
        let failed = TimingRecord(
            capturedAt: completed.addingTimeInterval(1),
            job: TimingJob(id: "job-8", runID: "run-9", forge: "github", runtime: "docker"),
            durationSeconds: 1, queueWaitSeconds: nil, outcome: .failure)
        store.write(successful)
        store.write(failed)

        let records = makeStore().allRecords()

        XCTAssertEqual(records.count, 2)
        let first = try XCTUnwrap(records.first { $0.job.id == "job-7" })
        XCTAssertEqual(first.job, successful.job)
        XCTAssertEqual(first.durationSeconds, 60)
        XCTAssertEqual(first.queueWaitSeconds, 5)
        XCTAssertEqual(first.outcome, .success)
        XCTAssertEqual(first.capturedAt.timeIntervalSince1970, completed.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(first.steps.count, 1)
        let step = try XCTUnwrap(first.steps.first)
        XCTAssertEqual(step.index, 0)
        XCTAssertEqual(step.name, "build")
        XCTAssertEqual(step.durationSeconds, 12)
        XCTAssertEqual(step.startedAt?.timeIntervalSince1970 ?? 0, started.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(step.finishedAt?.timeIntervalSince1970 ?? 0, completed.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(records.first { $0.job.id == "job-8" }?.outcome, .failure)
    }

    func testDisabledStoreReturnsNoPersistedRecords() {
        let store = makeStore(enabled: false)
        store.write(record(duration: 100))

        XCTAssertTrue(store.allRecords().isEmpty)
    }

    func testStepSamplesReturnSuccessfulStepsWithRuntime() {
        let store = makeStore()
        let completed = Date()
        let started = completed.addingTimeInterval(-60)
        store.write(
            TimingRecord(
                capturedAt: completed,
                job: TimingJob(id: "job-1", runID: "run-1", forge: "github", runtime: "tart"),
                durationSeconds: 60, queueWaitSeconds: nil, outcome: .success,
                steps: [
                    TimingStep(
                        index: 0, name: "Build", startedAt: started,
                        finishedAt: started.addingTimeInterval(20), durationSeconds: 20),
                    TimingStep(
                        index: 1, name: "Test", startedAt: started.addingTimeInterval(20), finishedAt: completed,
                        durationSeconds: 40),
                ]))
        store.write(
            TimingRecord(
                capturedAt: completed.addingTimeInterval(1),
                job: TimingJob(id: "job-2", runID: "run-1", forge: "github", runtime: "docker"),
                durationSeconds: 5, queueWaitSeconds: nil, outcome: .failure,
                steps: [
                    TimingStep(
                        index: 0, name: "Skipped", startedAt: started, finishedAt: completed, durationSeconds: 5)
                ]))

        let samples = store.stepSamples()

        XCTAssertEqual(samples.map(\.name), ["Build", "Test"])
        XCTAssertEqual(samples.map(\.runtime), ["tart", "tart"])
        XCTAssertEqual(samples.map(\.durationSeconds), [20, 40])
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
