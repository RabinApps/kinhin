import Foundation

// MARK: - ETA sample

/// One finished-job sample the estimator uses: the job's duration (or nil when
/// the provider did not supply both start and end). The estimator only uses
/// samples that have a duration.
public struct TimingSample: Sendable, Equatable {
    /// The job's duration in seconds.
    public let durationSeconds: Double
    /// The job's queue wait in seconds, nil when unknown.
    public let queueWaitSeconds: Double?
    /// The runtime the job executed on, so the estimator can filter by runtime.
    public let runtime: String
    /// When the record was captured, so lookback windows can exclude stale jobs.
    public let capturedAt: Date

    public init(durationSeconds: Double, queueWaitSeconds: Double?, runtime: String, capturedAt: Date) {
        self.durationSeconds = durationSeconds
        self.queueWaitSeconds = queueWaitSeconds
        self.runtime = runtime
        self.capturedAt = capturedAt
    }
}
