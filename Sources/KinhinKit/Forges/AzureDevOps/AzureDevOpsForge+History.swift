import Foundation

// MARK: - Finished-job history (ETA rebuild)

extension AzureDevOpsForge {
    /// Recent finished job requests in the pool that match this fleet's
    /// labels, within the lookback cutoff, newest first, at most `limit`.
    ///
    /// Uses the same pool job-request read as `jobOutcome`: the endpoint
    /// returns only a bounded window of recent completed requests and has no
    /// finish-time filter, so history older than that window is not read.
    /// Build timelines are not fetched, so records carry no steps.
    func finishedJobs(since: Date, limit: Int) async throws -> [ForgeFinishedJob]? {
        guard limit > 0 else { return [] }
        let requests: [AzureDevOpsJobRequest]
        do {
            requests = try await client.recentCompletedJobRequests(pool: pool, limit: limit)
        } catch ForgeAPIError.notFound {
            return nil
        }
        var jobs: [ForgeFinishedJob] = []
        for request in requests where request.isFinished && isOurs(request) {
            guard let result = JobOutcome.result(azureResult: request.result),
                let startedAt = PipelineParsing.date(request.assignTime),
                let completedAt = PipelineParsing.date(request.finishTime),
                completedAt >= since
            else { continue }
            let outcome = JobOutcome(result: result, startedAt: startedAt, completedAt: completedAt)
            jobs.append(ForgeFinishedJob(correlation: request.correlation, outcome: outcome))
        }
        jobs.sort { ($0.outcome.completedAt ?? .distantPast) > ($1.outcome.completedAt ?? .distantPast) }
        return Array(jobs.prefix(limit))
    }
}
