import Foundation

// MARK: - Finished-job history (ETA rebuild)

extension GitHubClient {
    /// Recent completed jobs finished since `since`, newest first, at most
    /// `limit`. Reads the scope's completed workflow runs newest first and
    /// stops once enough finished jobs are collected.
    public func finishedJobs(since: Date, limit: Int) async throws -> [ForgeFinishedJob]? {
        guard limit > 0 else { return [] }
        let runs = try await runs(status: "completed")
        var found: [ForgeFinishedJob] = []
        for run in runs {
            let repository = run.attributedRepository
            let resolved = repository ?? (credentials.isOrgScope ? nil : credentials.scope)
            let jobs = try await fetchJobs(runID: run.id, repository: repository)
            for job in jobs {
                guard job.status == "completed",
                    let started = PipelineParsing.date(job.startedAt),
                    let completed = PipelineParsing.date(job.completedAt),
                    completed >= since
                else { continue }
                let steps = (job.steps ?? []).sorted { ($0.number ?? 0) < ($1.number ?? 0) }.map { step in
                    PipelineStep(
                        name: step.name,
                        state: PipelineParsing.state(status: step.status, conclusion: step.conclusion),
                        startedAt: PipelineParsing.date(step.startedAt),
                        finishedAt: PipelineParsing.date(step.completedAt))
                }
                let outcome = JobOutcome(
                    result: JobOutcome.result(gitHubConclusion: job.conclusion), startedAt: started,
                    completedAt: completed, steps: steps)
                found.append(ForgeFinishedJob(correlation: job.correlation(repository: resolved), outcome: outcome))
            }
            if found.count >= limit { break }
        }
        found.sort { ($0.outcome.completedAt ?? .distantPast) > ($1.outcome.completedAt ?? .distantPast) }
        return Array(found.prefix(limit))
    }
}
