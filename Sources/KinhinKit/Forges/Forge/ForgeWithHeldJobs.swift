/// A forge whose `strict` runners hold their job before any of its code runs, until the host has closed the runner to
/// further jobs (Azure DevOps): the job can read the runner's credential, which would otherwise take another one.
protocol ForgeWithHeldJobs: Forge {
    /// Closes `runnerName` to new jobs if it has one, and reports what the forge then says, read afresh.
    func closeRunnerHoldingJob(named runnerName: String) async throws -> HeldJobState
    /// The guest script that lets the held job run. Exits with `notHeldExit` when the runner holds none.
    var releaseHeldJobScript: String { get }
    var notHeldExit: Int32 { get }
}

enum HeldJobState: Sendable, Equatable {
    /// The forge confirms the runner has a job and gets no other.
    case closed
    /// No job, or not confirmed yet: ask again.
    case open
    /// The runner has already finished a job, so this one is not its first.
    case secondJob
}
