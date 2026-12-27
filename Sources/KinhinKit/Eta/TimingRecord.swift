import Foundation

// MARK: - Finished-job timing record

/// One finished job's timings, as captured from provider job-outcome reads and
/// step traces. Used as the store's persisted row and the estimator's input.
public struct TimingRecord: Codable, Sendable, Equatable {
    /// When the record was written to the store.
    public let capturedAt: Date
    /// The job this timing belongs to, in the shape the fleet's running/queued
    /// job reports carry: run id + job id, plus the forge and the runtime that
    /// executed it so the same job shape can be attributed later.
    public let job: TimingJob
    /// How long the job took from start to finish, in seconds, nil when the
    /// provider did not supply both times.
    public let durationSeconds: Double?
    /// The job's queue wait (start - enqueued), in seconds, nil when the
    /// provider did not supply both times.
    public let queueWaitSeconds: Double?
    /// The job's provider verdict. Nil when the forge did not supply one.
    /// Failed, cancelled, timed-out and skipped jobs are kept for history but
    /// excluded from ETA samples.
    public let outcome: JobOutcome.Result?
    /// The steps the provider reported for this job, in the shape the ETA
    /// estimator uses for per-step projections.
    public let steps: [TimingStep]

    public init(
        capturedAt: Date = Date(),
        job: TimingJob,
        durationSeconds: Double?,
        queueWaitSeconds: Double?,
        outcome: JobOutcome.Result? = nil,
        steps: [TimingStep] = []
    ) {
        self.capturedAt = capturedAt
        self.job = job
        self.durationSeconds = durationSeconds
        self.queueWaitSeconds = queueWaitSeconds
        self.outcome = outcome
        self.steps = steps
    }
}

/// The identity of a job as the ETA store attributes it: the job id the forge
/// supplied (run id + job id when both exist), the forge, and the runtime the
/// job executed on.
public struct TimingJob: Codable, Sendable, Equatable {
    /// The job id the provider supplied, nil when unknown.
    public let id: String?
    /// The run id the provider supplied, nil when unknown.
    public let runID: String?
    /// The forge this job came from.
    public let forge: String
    /// The runtime that executed the job (a `RuntimeID` raw value).
    public let runtime: String

    public init(id: String?, runID: String?, forge: String, runtime: String) {
        self.id = id
        self.runID = runID
        self.forge = forge
        self.runtime = runtime
    }
}

/// One step of a finished job, as the ETA estimator uses for per-step
/// projections.
public struct TimingStep: Codable, Sendable, Equatable {
    /// Step position within the job, 0-based where known.
    public let index: Int?
    /// Human step name, nil when unknown.
    public let name: String?
    /// When the step started, nil when unknown.
    public let startedAt: Date?
    /// When the step finished, nil when unknown.
    public let finishedAt: Date?
    /// Step duration in seconds, nil when the provider did not supply both times.
    public let durationSeconds: Double?

    public init(
        index: Int? = nil,
        name: String? = nil,
        startedAt: Date? = nil,
        finishedAt: Date? = nil,
        durationSeconds: Double? = nil
    ) {
        self.index = index
        self.name = name
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.durationSeconds = durationSeconds
    }
}
