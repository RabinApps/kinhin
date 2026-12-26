import Foundation

#if canImport(SQLite3)
    import SQLite3
#else
    import CSQLite
#endif

// MARK: - ETA step samples

extension TimingStore {
    /// Successful finished-step samples within the lookback window, with the
    /// runtime of the job that ran each step, oldest first.
    public func stepSamples() -> [StepTimingSample] {
        guard config.enabled else { return [] }
        return db.withLock { $0.selectStepSamples(lookbackDays: config.lookbackDays) }
    }
}

extension SQLiteDB {
    func selectStepSamples(lookbackDays: Int) -> [StepTimingSample] {
        guard let handle else { return [] }
        let cutoff = Date().addingTimeInterval(-Double(lookbackDays * 86400)).timeIntervalSince1970
        let sql = """
            SELECT s.step_name, j.runtime, s.duration_seconds
            FROM step_timings s
            JOIN job_timings j ON j.run_id = s.run_id AND j.job_id = s.job_id
            WHERE j.captured_at >= ?
                AND s.step_name IS NOT NULL AND s.step_name <> ''
                AND s.duration_seconds IS NOT NULL AND s.duration_seconds > 0
                AND (j.outcome IS NULL OR j.outcome = 'success')
            ORDER BY s.id ASC
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else { return [] }
        defer { sqlite3_finalize(s) }
        sqlite3_bind_double(s, 1, cutoff)
        var out: [StepTimingSample] = []
        while sqlite3_step(s) == SQLITE_ROW {
            guard let namePtr = sqlite3_column_text(s, 0) else { continue }
            let name = String(cString: UnsafePointer(namePtr))
            let runtime: String
            if let runtimePtr = sqlite3_column_text(s, 1) {
                runtime = String(cString: UnsafePointer(runtimePtr))
            } else {
                runtime = ""
            }
            out.append(
                StepTimingSample(
                    name: name, runtime: runtime, durationSeconds: sqlite3_column_double(s, 2)))
        }
        return out
    }
}
