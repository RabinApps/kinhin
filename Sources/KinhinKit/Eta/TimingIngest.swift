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
        vmRuntime: String,
        observedDurationSeconds: Double? = nil
    ) -> TimingRecord {
        let corr = trace.correlation
        let jobID = corr?.jobID.flatMap { $0.isEmpty ? nil : $0 }
        let runID = corr?.runID.flatMap { $0.isEmpty ? nil : $0 }
        // Provider start/end for the job, falling back to the correlation's
        // times and then to kinhin's own observed run duration.
        let startedAt = outcome?.startedAt ?? corr?.startedAt
        let completedAt = outcome?.completedAt ?? corr?.completedAt
        let providerDuration = startedAt.flatMap { s in completedAt.map { c in max(0, c.timeIntervalSince(s)) } }
        let duration = providerDuration ?? observedDurationSeconds
        // Queue wait: provider gave both enqueued and started.
        let queueWait = corr?.enqueuedAt.flatMap { e in startedAt.map { s in max(0, s.timeIntervalSince(e)) } }
        // Steps the provider reported for this job.
        let steps = timingSteps(outcome?.steps ?? [])
        return TimingRecord(
            job: TimingJob(
                id: jobID,
                runID: runID,
                forge: trace.forge,
                runtime: vmRuntime
            ),
            durationSeconds: duration,
            queueWaitSeconds: queueWait,
            outcome: outcome?.result,
            steps: steps
        )
    }

    /// Build a `TimingRecord` from a job a forge lists as finished, with no
    /// local VM trace. The record's capture time is the job's completion time,
    /// so the lookback window and recency confidence use when the job ran.
    static func record(for finished: ForgeFinishedJob, forge: String, vmRuntime: String) -> TimingRecord {
        let corr = finished.correlation
        let outcome = finished.outcome
        let jobID = corr.jobID.flatMap { $0.isEmpty ? nil : $0 }
        let runID = corr.runID.flatMap { $0.isEmpty ? nil : $0 }
        let startedAt = outcome.startedAt ?? corr.startedAt
        let completedAt = outcome.completedAt ?? corr.completedAt
        let duration = startedAt.flatMap { s in completedAt.map { c in max(0, c.timeIntervalSince(s)) } }
        let queueWait = corr.enqueuedAt.flatMap { e in startedAt.map { s in max(0, s.timeIntervalSince(e)) } }
        return TimingRecord(
            capturedAt: completedAt ?? Date(),
            job: TimingJob(id: jobID, runID: runID, forge: forge, runtime: vmRuntime),
            durationSeconds: duration,
            queueWaitSeconds: queueWait,
            outcome: outcome.result,
            steps: timingSteps(outcome.steps)
        )
    }

    private static func timingSteps(_ steps: [PipelineStep]) -> [TimingStep] {
        steps.enumerated().map { index, step in
            TimingStep(
                index: index,
                name: step.name.isEmpty ? nil : step.name,
                startedAt: step.startedAt,
                finishedAt: step.finishedAt,
                durationSeconds: step.startedAt.flatMap { s in
                    step.finishedAt.map { f in max(0, f.timeIntervalSince(s)) }
                }
            )
        }
    }
}
