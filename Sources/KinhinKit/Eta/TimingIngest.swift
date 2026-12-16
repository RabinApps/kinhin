import Foundation

// MARK: - ETA ingest

/// Turns a finished job's trace plus provider outcome into a `TimingRecord`
/// the store can persist. The ingest layer owns the shape conversion: the store
/// keeps `TimingRecord`; the engine owns `JobTrace` and the provider outcomes.
///
/// This is a best-effort converter: when the provider did not supply a start or
/// end time, the corresponding duration is nil and the store keeps the record
/// without using it for ETA (the store only uses samples with a duration).
public enum TimingIngest {
    /// Build a `TimingRecord` from a finished job's trace and provider outcome.
    /// `jobID` and `runID` come from the trace's correlation when present; the
    /// runtime comes from the VM record that is executing the job.
    static func record(
        for trace: JobTrace,
        outcome: JobOutcome?,
        vmRuntime: String
    ) -> TimingRecord {
        let corr = trace.correlation
        let jobID = corr?.jobID.flatMap { $0.isEmpty ? nil : $0 }
        let runID = corr?.runID.flatMap { $0.isEmpty ? nil : $0 }
        // Provider start/end for the job.
        let startedAt = outcome?.startedAt
        let completedAt = outcome?.completedAt
        let duration = startedAt.flatMap { s in completedAt.map { c in max(0, c.timeIntervalSince(s)) } }
        // Queue wait: provider gave both enqueued and started.
        let queueWait = corr?.enqueuedAt.flatMap { e in startedAt.map { s in max(0, s.timeIntervalSince(e)) } }
        // Steps the provider reported for this job.
        let steps =
            outcome?.steps.map { step in
                TimingStep(
                    index: nil,
                    name: step.name.isEmpty ? nil : step.name,
                    startedAt: step.startedAt,
                    finishedAt: step.finishedAt,
                    durationSeconds: step.startedAt.flatMap { s in
                        step.finishedAt.map { f in max(0, f.timeIntervalSince(s)) }
                    }
                )
            } ?? []
        return TimingRecord(
            job: TimingJob(
                id: jobID,
                runID: runID,
                forge: trace.forge,
                runtime: vmRuntime
            ),
            durationSeconds: duration,
            queueWaitSeconds: queueWait,
            steps: steps
        )
    }
}
