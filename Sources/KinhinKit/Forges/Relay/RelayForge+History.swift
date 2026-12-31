import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - Finished-job history (ETA rebuild)

extension RelayForge {
    /// This machine's finished Relay jobs since `since`, newest first, at most `limit`, from
    /// `GET /api/machines/me/jobs` (the server keeps a week). Jobs still waiting or running, and finished ones the
    /// server sent without both a start and an end time, are left out.
    func finishedJobs(since: Date, limit: Int) async throws -> [ForgeFinishedJob]? {
        guard limit > 0 else { return [] }
        let query = RelayJobsQuery(limit: min(limit, 100), since: Int(since.timeIntervalSince1970 * 1000))
        let data = try await client.machine(token: await listener.token).jobs(query)
        guard let list = RelayJobList(data: data) else {
            throw RelayError.unexpectedResponse("the jobs list was not a JSON object")
        }
        let finished = list.entries.compactMap { Self.finishedJob($0, since: since) }
        return Array(
            finished.sorted { ($0.outcome.completedAt ?? .distantPast) > ($1.outcome.completedAt ?? .distantPast) }
                .prefix(limit))
    }

    static func finishedJob(_ entry: RelayJobList.Entry, since: Date) -> ForgeFinishedJob? {
        let result: JobOutcome.Result?
        switch entry.state {
        case .waiting, .running: return nil
        case .succeeded: result = .success
        case .failed: result = .failure
        case .cancelled: result = .cancellation
        case .other("skipped"): result = .skip
        case .other("timed_out"): result = .timeout
        case .other: result = nil
        }
        guard let started = entry.startedAt, let completed = entry.finishedAt, completed >= since else { return nil }
        let correlation = JobCorrelation(
            runID: entry.runID, runAttempt: entry.runAttempt, jobID: String(entry.id), workflow: entry.workflow,
            jobName: entry.name, repository: entry.repo.isEmpty ? nil : entry.repo, enqueuedAt: entry.queuedAt,
            startedAt: started, completedAt: completed)
        return ForgeFinishedJob(
            correlation: correlation, outcome: JobOutcome(result: result, startedAt: started, completedAt: completed))
    }
}
