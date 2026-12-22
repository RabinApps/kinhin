/// A forge that can issue a credential good for one job it names (Buildkite's job acquisition tokens). A `strict`
/// runner registers with it instead of the shared registration token, which could take any job.
protocol ForgeWithJobAcquisition: Forge {
    /// Reserves a waiting job that a runner with the pool's `labels` can take and returns its credential; nil when no
    /// such job waits. `runnerName` is the runner that will run it (see `Forge.runnersReportedFinished`).
    func acquireJob(runnerName: String, labels: [String]?) async throws -> JobAcquisition?

    /// What the forge says about the unfinished job `jobID`, for telemetry; nil when it is not listed.
    func correlation(ofJob jobID: String) async throws -> JobCorrelation?
}

/// One job's credential.
struct JobAcquisition: Sendable, Equatable {
    let jobID: String
    let token: String
}
