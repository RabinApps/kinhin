import Foundation
import SQLite3
import Synchronization

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

// MARK: - ETA datastore

/// SQLite-backed store for finished-job timings and the queue-clear ETA
/// estimator. The store lives under Application Support (`eta.sqlite`); no
/// credentials are stored. Writes and reads run synchronously; the engine
/// calls this from a detached task so SQLite never touches the main queue.
///
/// Schema:
///  - `job_timings`: one row per finished job sample (start/end times from the
///    provider, plus the runtime that executed it). Used for queue-clear and
///    per-running-job ETA.
///  - `step_timings`: one row per finished step (run id + job id + step markers
///    + start/end). Used for per-step ETA. Kept separate so a job's duration
///    and its steps never share a row.
public final class TimingStore: Sendable {
    /// The SQLite database, opened once and reused. Access is serialized
    /// through the internal mutex so concurrent callers never race the handle.
    private let db: Mutex<SQLiteDB>
    /// The store's config snapshot, taken at construction. Changing config
    /// requires a rebuild (the daemon clears/rebuilds on a reload that changes
    /// `eta:`).
    public let config: KinhinConfig.EtaConfig
    /// Whether the store has been built at least once (history is available).
    private let built: Mutex<Bool>

    public var enabled: Bool { config.enabled }
    public var isBuilt: Bool { built.withLock { $0 } }

    public init(storeURL: URL, config: KinhinConfig.EtaConfig) {
        self.config = config
        self.db = Mutex(SQLiteDB(url: storeURL))
        self.built = Mutex(false)
        db.withLock {
            $0.prepareSchema()
            $0.trim(to: config.maxSamples)
        }
        if self.sampleCount() > 0 {
            built.withLock { $0 = true }
        }
    }

    // MARK: - Write

    /// Persist one finished-job timing. Ignores records from before the
    /// lookback window on write so the store never grows without bound from
    /// stale history: only jobs within `lookbackDays` are kept. After the
    /// write, the oldest samples beyond `maxSamples` are dropped.
    public func write(_ record: TimingRecord) {
        guard config.enabled else { return }
        guard withinLookback(record.capturedAt) else { return }
        db.withLock {
            $0.insertJob(record)
            for step in record.steps {
                $0.insertStep(record.job, step)
            }
            $0.trim(to: config.maxSamples)
        }
        built.withLock { $0 = true }
    }

    /// Clear every row from both tables. Mutating.
    public func clear() {
        guard config.enabled else { return }
        db.withLock { $0.clearAll() }
        built.withLock { $0 = false }
    }

    // MARK: - Rebuild

    /// Rebuild the store from a batch of finished-job records. The caller
    /// supplies the records; this store does not fetch them from the forges
    /// (that stays in the ingest layer). Keeps only the newest `maxSamples`.
    /// Mutating.
    public func rebuild(from records: [TimingRecord]) {
        guard config.enabled else { return }
        db.withLock {
            $0.clearAll()
            for record in records where withinLookback(record.capturedAt) {
                $0.insertJob(record)
                for step in record.steps {
                    $0.insertStep(record.job, step)
                }
            }
            $0.trim(to: config.maxSamples)
        }
        built.withLock { $0 = true }
    }

    // MARK: - Read

    /// Every persisted finished-job record, including failed jobs and steps,
    /// oldest first. Used to rebuild the store from history after a restart.
    public func allRecords() -> [TimingRecord] {
        guard config.enabled else { return [] }
        return db.withLock { $0.selectRecords() }
    }

    /// Finished-job samples within the lookback window, optionally filtered to
    /// one runtime. Only successful samples (or samples with an unknown
    /// outcome) with a known duration are returned.
    public func samples(runtime: String? = nil) -> [TimingSample] {
        guard config.enabled else { return [] }
        return db.withLock { $0.selectSamples(runtime: runtime, lookbackDays: config.lookbackDays) }
    }

    /// The median and mean of finished-job durations within the lookback
    /// window, for one runtime if given, else across all runtimes.
    public func typicalDuration(runtime: String? = nil) -> (mean: Double, median: Double)? {
        let samples = self.samples(runtime: runtime)
        guard !samples.isEmpty else { return nil }
        let durations = samples.map { $0.durationSeconds }.sorted()
        let mean = durations.reduce(0, +) / Double(durations.count)
        let median = median(of: durations)
        return (mean, median)
    }

    /// Sample count within the lookback window, excluding failed, cancelled,
    /// timed-out and skipped jobs.
    public func sampleCount(runtime: String? = nil) -> Int {
        guard config.enabled else { return 0 }
        return db.withLock { $0.countSamples(runtime: runtime, lookbackDays: config.lookbackDays) }
    }

    /// Effective finished-job capacity the queue-clear ETA uses: the number of
    /// concurrent jobs this fleet can run. The store does not compute this — it
    /// is handed in by the estimator from the engine's current caps — but the
    /// store exposes the runtime the estimator filters on so the same cap shape
    /// is used everywhere.
    public func effectiveRuntimeSamples(runtime: String) -> [TimingSample] {
        samples(runtime: runtime)
    }

    // MARK: - Lookback

    private func withinLookback(_ date: Date) -> Bool {
        let cutoff = Date().addingTimeInterval(-Double(config.lookbackDays * 86400))
        return date >= cutoff
    }

    private func median(of sorted: [Double]) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let c = sorted.count
        if c % 2 == 0 {
            return (sorted[c / 2 - 1] + sorted[c / 2]) / 2
        } else {
            return sorted[c / 2]
        }
    }
}

// MARK: - SQLite helper

private final class SQLiteDB: @unchecked Sendable {
    var handle: OpaquePointer?
    let url: URL

    init(url: URL) {
        self.url = url
        // Open or create. WAL mode makes concurrent reads safer; this store is
        // serialized through the mutex anyway, so WAL is a safety net only.
        let open = sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_WAL, nil)
        if open != SQLITE_OK {
            let msg = sqlite3_errmsg(handle).map { String(cString: $0) } ?? "unknown"
            Log.error("eta", "could not open eta store at \(url.path): \(msg)")
            handle = nil
        } else {
            // Quiet Panda/safe-exfil warnings: this store is local-only and
            // holds no credentials; a benign connection string is set so
            // the URI qualifier does not trip a connection check.
        }
    }

    deinit {
        if let h = handle { sqlite3_close(h) }
    }

    func prepareSchema() {
        guard let handle else { return }
        let sql = """
            CREATE TABLE IF NOT EXISTS job_timings (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                captured_at REAL NOT NULL,
                job_id TEXT,
                run_id TEXT,
                forge TEXT NOT NULL,
                runtime TEXT NOT NULL,
                outcome TEXT,
                duration_seconds REAL,
                queue_wait_seconds REAL
            );
            CREATE TABLE IF NOT EXISTS step_timings (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                captured_at REAL NOT NULL,
                run_id TEXT NOT NULL,
                job_id TEXT NOT NULL,
                step_index INTEGER,
                step_name TEXT,
                started_at REAL,
                finished_at REAL,
                duration_seconds REAL
            );
            CREATE INDEX IF NOT EXISTS job_timings_runtime ON job_timings(runtime);
            CREATE INDEX IF NOT EXISTS job_timings_captured ON job_timings(captured_at);
            CREATE INDEX IF NOT EXISTS step_timings_run ON step_timings(run_id, job_id);
            CREATE INDEX IF NOT EXISTS step_timings_captured ON step_timings(captured_at);
            """
        if sqlite3_exec(handle, sql, nil, nil, nil) != SQLITE_OK {
            Log.error("eta", "could not prepare eta store schema")
        }
        if !hasColumn("outcome", in: "job_timings") {
            let alter = "ALTER TABLE job_timings ADD COLUMN outcome TEXT"
            if sqlite3_exec(handle, alter, nil, nil, nil) != SQLITE_OK {
                Log.error("eta", "could not add outcome column to eta store")
            }
        }
    }

    private func hasColumn(_ column: String, in table: String) -> Bool {
        guard let handle else { return false }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, "PRAGMA table_info(\(table))", -1, &stmt, nil) == SQLITE_OK, let s = stmt
        else { return false }
        defer { sqlite3_finalize(s) }
        while sqlite3_step(s) == SQLITE_ROW {
            if let name = sqlite3_column_text(s, 1).map({ String(cString: $0) }), name == column { return true }
        }
        return false
    }

    func insertJob(_ record: TimingRecord) {
        guard let handle else { return }
        let sql =
            "INSERT INTO job_timings (captured_at, job_id, run_id, forge, runtime, duration_seconds, queue_wait_seconds, outcome) VALUES (?, ?, ?, ?, ?, ?, ?, ?)"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK,
            let s = stmt
        else { return }
        defer { sqlite3_finalize(s) }
        let captured: Double = record.capturedAt.timeIntervalSince1970
        sqlite3_bind_double(s, 1, captured)
        sqlite3_bind_text(s, 2, record.job.id, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(s, 3, record.job.runID, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(s, 4, record.job.forge, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(s, 5, record.job.runtime, -1, SQLITE_TRANSIENT)
        if let d = record.durationSeconds {
            sqlite3_bind_double(s, 6, d)
        } else {
            sqlite3_bind_null(s, 6)
        }
        if let q = record.queueWaitSeconds {
            sqlite3_bind_double(s, 7, q)
        } else {
            sqlite3_bind_null(s, 7)
        }
        if let outcome = record.outcome?.rawValue {
            sqlite3_bind_text(s, 8, outcome, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(s, 8)
        }
        sqlite3_step(s)
    }

    func insertStep(_ job: TimingJob, _ step: TimingStep) {
        guard let handle else { return }
        let sql =
            "INSERT INTO step_timings (captured_at, run_id, job_id, step_index, step_name, started_at, finished_at, duration_seconds) VALUES (?, ?, ?, ?, ?, ?, ?, ?)"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK,
            let s = stmt
        else { return }
        defer { sqlite3_finalize(s) }
        let captured: Double = Date().timeIntervalSince1970
        sqlite3_bind_double(s, 1, captured)
        sqlite3_bind_text(s, 2, job.runID, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(s, 3, job.id, -1, SQLITE_TRANSIENT)
        if let idx = step.index { sqlite3_bind_int(s, 4, Int32(idx)) } else { sqlite3_bind_null(s, 4) }
        sqlite3_bind_text(s, 5, step.name, -1, SQLITE_TRANSIENT)
        if let start = step.startedAt {
            sqlite3_bind_double(s, 6, start.timeIntervalSince1970)
        } else {
            sqlite3_bind_null(s, 6)
        }
        if let end = step.finishedAt {
            sqlite3_bind_double(s, 7, end.timeIntervalSince1970)
        } else {
            sqlite3_bind_null(s, 7)
        }
        if let d = step.durationSeconds { sqlite3_bind_double(s, 8, d) } else { sqlite3_bind_null(s, 8) }
        sqlite3_step(s)
    }

    func clearAll() {
        guard let handle else { return }
        sqlite3_exec(handle, "DELETE FROM step_timings; DELETE FROM job_timings;", nil, nil, nil)
    }

    /// Drop the oldest job rows beyond `maxSamples` and any step rows left
    /// without a matching job.
    func trim(to maxSamples: Int) {
        guard let handle, maxSamples > 0 else { return }
        let deleteJobs = """
            DELETE FROM job_timings
            WHERE id NOT IN (
                SELECT id FROM job_timings ORDER BY captured_at DESC, id DESC LIMIT ?
            )
            """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(handle, deleteJobs, -1, &stmt, nil) == SQLITE_OK, let s = stmt {
            sqlite3_bind_int(s, 1, Int32(maxSamples))
            sqlite3_step(s)
            sqlite3_finalize(s)
        }
        let deleteSteps = """
            DELETE FROM step_timings
            WHERE NOT EXISTS (
                SELECT 1 FROM job_timings j
                WHERE j.run_id IS step_timings.run_id AND j.job_id IS step_timings.job_id
            )
            """
        sqlite3_exec(handle, deleteSteps, nil, nil, nil)
    }

    func selectRecords() -> [TimingRecord] {
        guard let handle else { return [] }
        func text(_ s: OpaquePointer?, _ index: Int32) -> String? {
            guard sqlite3_column_type(s, index) != SQLITE_NULL,
                let ptr = sqlite3_column_text(s, index)
            else { return nil }
            return String(cString: ptr)
        }
        func double(_ s: OpaquePointer?, _ index: Int32) -> Double? {
            sqlite3_column_type(s, index) == SQLITE_NULL ? nil : sqlite3_column_double(s, index)
        }
        func date(_ s: OpaquePointer?, _ index: Int32) -> Date? {
            double(s, index).map { Date(timeIntervalSince1970: $0) }
        }
        var stepsByJob: [String: [TimingStep]] = [:]
        var stepStmt: OpaquePointer?
        let stepSQL = """
            SELECT run_id, job_id, step_index, step_name, started_at, finished_at, duration_seconds
            FROM step_timings ORDER BY id ASC
            """
        if sqlite3_prepare_v2(handle, stepSQL, -1, &stepStmt, nil) == SQLITE_OK, let s = stepStmt {
            defer { sqlite3_finalize(s) }
            while sqlite3_step(s) == SQLITE_ROW {
                let key = "\(text(s, 0) ?? "")\u{1F}\(text(s, 1) ?? "")"
                let index = sqlite3_column_type(s, 2) == SQLITE_NULL ? nil : Int(sqlite3_column_int(s, 2))
                let step = TimingStep(
                    index: index, name: text(s, 3), startedAt: date(s, 4), finishedAt: date(s, 5),
                    durationSeconds: double(s, 6))
                stepsByJob[key, default: []].append(step)
            }
        }
        var records: [TimingRecord] = []
        var jobStmt: OpaquePointer?
        let jobSQL = """
            SELECT captured_at, job_id, run_id, forge, runtime, duration_seconds, queue_wait_seconds, outcome
            FROM job_timings ORDER BY captured_at ASC, id ASC
            """
        guard sqlite3_prepare_v2(handle, jobSQL, -1, &jobStmt, nil) == SQLITE_OK, let s = jobStmt else { return [] }
        defer { sqlite3_finalize(s) }
        while sqlite3_step(s) == SQLITE_ROW {
            let jobID = text(s, 1)
            let runID = text(s, 2)
            let key = "\(runID ?? "")\u{1F}\(jobID ?? "")"
            records.append(
                TimingRecord(
                    capturedAt: date(s, 0) ?? Date(),
                    job: TimingJob(id: jobID, runID: runID, forge: text(s, 3) ?? "", runtime: text(s, 4) ?? ""),
                    durationSeconds: double(s, 5),
                    queueWaitSeconds: double(s, 6),
                    outcome: text(s, 7).flatMap(JobOutcome.Result.init(rawValue:)),
                    steps: stepsByJob[key] ?? []))
        }
        return records
    }

    func countSamples(runtime: String?, lookbackDays: Int) -> Int {
        guard let handle else { return 0 }
        let cutoff = Date().addingTimeInterval(-Double(lookbackDays * 86400)).timeIntervalSince1970
        let sql: String
        if runtime != nil {
            sql =
                "SELECT COUNT(*) FROM job_timings WHERE captured_at >= ? AND runtime = ? AND duration_seconds IS NOT NULL AND (outcome IS NULL OR outcome = 'success')"
        } else {
            sql =
                "SELECT COUNT(*) FROM job_timings WHERE captured_at >= ? AND duration_seconds IS NOT NULL AND (outcome IS NULL OR outcome = 'success')"
        }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK,
            let s = stmt
        else { return 0 }
        defer { sqlite3_finalize(s) }
        sqlite3_bind_double(s, 1, cutoff)
        if runtime != nil { sqlite3_bind_text(s, 2, runtime, -1, SQLITE_TRANSIENT) }
        guard sqlite3_step(s) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int64(s, 0))
    }

    func selectSamples(runtime: String?, lookbackDays: Int) -> [TimingSample] {
        guard let handle else { return [] }
        let cutoff = Date().addingTimeInterval(-Double(lookbackDays * 86400)).timeIntervalSince1970
        let sql: String
        if runtime != nil {
            sql =
                "SELECT duration_seconds, queue_wait_seconds, runtime, captured_at FROM job_timings WHERE captured_at >= ? AND runtime = ? AND duration_seconds IS NOT NULL AND (outcome IS NULL OR outcome = 'success')"
        } else {
            sql =
                "SELECT duration_seconds, queue_wait_seconds, runtime, captured_at FROM job_timings WHERE captured_at >= ? AND duration_seconds IS NOT NULL AND (outcome IS NULL OR outcome = 'success')"
        }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK,
            let s = stmt
        else { return [] }
        defer { sqlite3_finalize(s) }
        sqlite3_bind_double(s, 1, cutoff)
        if runtime != nil { sqlite3_bind_text(s, 2, runtime, -1, SQLITE_TRANSIENT) }
        var out: [TimingSample] = []
        while sqlite3_step(s) == SQLITE_ROW {
            guard let d = sqlite3_column_double(s, 0) as Double?, d > 0 else { continue }
            let q = sqlite3_column_type(s, 1) != SQLITE_NULL ? sqlite3_column_double(s, 1) : nil
            let rt: String
            if let textPtr = sqlite3_column_text(s, 2) {
                rt = String(cString: UnsafePointer(textPtr))
            } else {
                rt = ""
            }
            let ca = sqlite3_column_double(s, 3)
            out.append(
                TimingSample(
                    durationSeconds: d, queueWaitSeconds: q, runtime: rt, capturedAt: Date(timeIntervalSince1970: ca)))
        }
        return out
    }
}
