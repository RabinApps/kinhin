import Foundation

// MARK: - Job acquisition tokens

/// A `strict` runner gets a token for one job instead of the cluster agent token, which would register more agents and
/// take any job. kinhin, as a stack, reserves a waiting job its tags can take and has Buildkite issue the token; the
/// agent starts with `BUILDKITE_AGENT_ACQUIRE_JOB`, runs that job and exits.
/// https://buildkite.com/docs/agent/self-hosted/job-acquisition-tokens
extension BuildkiteForge: ForgeWithJobAcquisition {
    func acquireJob(runnerName: String, labels poolLabels: [String]?) async throws -> JobAcquisition? {
        let tags = RunnerBootstrap.buildkiteTags(accountLabels: labels, poolLabels: poolLabels)
        let queue = Self.queueKey(labels: tags, default: defaultQueue)
        // An instance made for one job's size is left to a job that asks for it.
        let sized = tags.contains(where: JobResources.isSizeLabel)
        return try await jobClaims.acquire(runnerName: runnerName, queue: queue) { [defaultQueue] rules in
            Self.tags(tags, satisfy: rules, defaultQueue: defaultQueue)
                && (!sized || rules.contains(where: JobResources.isSizeLabel))
        }
    }

    func correlation(ofJob jobID: String) async throws -> JobCorrelation? {
        if let job = try await jobs().first(where: { $0.id == jobID }) { return job.correlation }
        buildList.invalidate()  // The shared list can be older than the job.
        return try await jobs().first { $0.id == jobID }?.correlation
    }

    /// The runners whose job has ended: a short job can start and finish between two reads of the agent list.
    func runnersReportedFinished(_ names: [String]) async -> Set<String> {
        await jobClaims.finishedRunners(names)
    }
}
