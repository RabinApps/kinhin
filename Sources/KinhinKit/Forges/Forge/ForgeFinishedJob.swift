import Foundation

// MARK: - Finished job history

/// One finished job a forge lists from its history, used by `kinhin eta
/// rebuild` when the local store has no history (for example after a restart).
/// Every field is optional except the identifiers, and the outcome carries
/// what the forge reported: times, verdict and steps.
public struct ForgeFinishedJob: Sendable, Equatable {
    /// Run, job, repository and queue/start/end times as the forge reported them.
    public let correlation: JobCorrelation
    /// The job's verdict, start/end times and steps.
    public let outcome: JobOutcome

    public init(correlation: JobCorrelation, outcome: JobOutcome) {
        self.correlation = correlation
        self.outcome = outcome
    }
}
