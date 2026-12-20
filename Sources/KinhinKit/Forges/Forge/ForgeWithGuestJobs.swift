import Foundation

/// A forge that never says which runner ran a job (Bitbucket), whose runner writes it to its own log in the guest. The
/// log tells a runner that has worked, and must be replaced, from one that has only waited.
protocol ForgeWithGuestJobs: Forge {
    /// A guest script that prints what `runners` logged about their jobs, for `guestJobs(from:)`.
    func guestJobsScript(runners: [String]) -> String
    /// What the script's output says, or nil when it found no runner log.
    func guestJobs(from output: String) -> GuestJobs?
    /// The same from a runner log on this Mac (`OutsideRunner`), whose times are in `timeZone`.
    func guestJobs(fromLog log: Data, timeZone: TimeZone) -> GuestJobs?
}

/// The jobs an instance's runners have taken since they started.
struct GuestJobs: Sendable, Equatable {
    /// Some runner took a job, finished or not.
    var ranJob: Bool
    /// The last finished job's times and result, when the log has them.
    var lastOutcome: JobOutcome?
}
