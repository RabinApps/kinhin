import Foundation

// MARK: - Finished-job history (ETA rebuild)

extension GiteaClient {
    /// Recent successful jobs finished since `since`, newest first, at most
    /// `limit`, for rebuilding ETA history.
    ///
    /// Gitea 1.25+ filters `/actions/jobs` by `status` on the server and
    /// returns job-level start and finish times. Forgejo is skipped (nil):
    /// its repo task list (Forgejo 16+) accepts `status` but returns
    /// `run_started_at` (the run's start) and `updated_at` instead of job
    /// start/finish times, its v17 run-jobs list has no job timestamps, and it
    /// has no org-level task list. Older Gitea servers answer 404, which also
    /// returns nil.
    func finishedJobs(since: Date, limit: Int) async throws -> [ForgeFinishedJob]? {
        guard limit > 0 else { return [] }
        guard credentials.forge != .forgejo else { return nil }
        do {
            let first = try await jobPage(page: 1, limit: Self.historyPageLimit)
            guard !first.jobs.isEmpty else { return [] }
            let total = first.totalCount ?? first.jobs.count
            let pageSize = first.jobs.count
            var found: [ForgeFinishedJob] = []
            var seen = Set<String>()
            func collect(_ batch: [GiteaJob]) -> Int {
                var recent = 0
                for job in batch {
                    guard let mapped = Self.finishedJob(job, scope: credentials.scope),
                        let completed = mapped.outcome.completedAt, completed >= since
                    else { continue }
                    recent += 1
                    if let id = mapped.correlation.jobID, seen.insert(id).inserted {
                        found.append(mapped)
                    }
                }
                return recent
            }
            let firstRecent = collect(first.jobs)
            if total > pageSize {
                // Gitea 1.27+ honours `sort=id&order=desc`; older releases
                // list ascending and ignore the order, so walk from the last
                // page back to the newest jobs instead of the first page.
                let descending = (first.jobs.first?.id ?? 0) > (first.jobs.last?.id ?? 0)
                if descending {
                    var page = 2
                    var recent = firstRecent
                    while found.count < limit, page <= Self.maxHistoryPages, recent > 0 {
                        let batch = try await jobPage(page: page, limit: Self.historyPageLimit)
                        if batch.jobs.isEmpty { break }
                        recent = collect(batch.jobs)
                        page += 1
                    }
                } else {
                    let lastPage = (total + pageSize - 1) / pageSize
                    var page = lastPage
                    var fetched = 1
                    var recent = 1
                    while found.count < limit, fetched < Self.maxHistoryPages, page >= 2, recent > 0 {
                        let batch = try await jobPage(page: page, limit: Self.historyPageLimit)
                        if batch.jobs.isEmpty { break }
                        recent = collect(batch.jobs)
                        page -= 1
                        fetched += 1
                    }
                }
            }
            found.sort { ($0.outcome.completedAt ?? .distantPast) > ($1.outcome.completedAt ?? .distantPast) }
            return Array(found.prefix(limit))
        } catch ForgeAPIError.notFound {
            return nil
        }
    }

    private static let historyPageLimit = 50
    private static let maxHistoryPages = 10

    private func jobPage(page: Int, limit: Int) async throws -> (jobs: [GiteaJob], totalCount: Int?) {
        let path =
            "\(credentials.actionsBase)/jobs?status=success&page=\(page)&limit=\(limit)&sort=id&order=desc"
        let (data, response) = try await send(path: path)
        do {
            let wrapper = try JSONDecoder().decode(JobsWrapper.self, from: data)
            let headerCount = response.value(forHTTPHeaderField: "X-Total-Count").flatMap(Int.init)
            return (wrapper.jobs, wrapper.total_count ?? headerCount)
        } catch {
            throw ForgeAPIError.decoding(forge: .gitea, what: "jobs: \(error.localizedDescription)")
        }
    }

    private static func finishedJob(_ job: GiteaJob, scope: String) -> ForgeFinishedJob? {
        guard let id = job.id,
            let startedAt = PipelineParsing.date(job.startedAt),
            let completedAt = PipelineParsing.date(job.completedAt)
        else { return nil }
        let repository = job.repository ?? (scope.contains("/") ? scope : nil)
        let steps = (job.steps ?? []).sorted { ($0.number ?? 0) < ($1.number ?? 0) }.map { step in
            PipelineStep(
                name: step.name,
                state: PipelineParsing.state(status: step.status, conclusion: step.conclusion ?? step.status),
                startedAt: PipelineParsing.date(step.startedAt),
                finishedAt: PipelineParsing.date(step.completedAt))
        }
        let correlation = JobCorrelation(
            runID: job.runID.map(String.init), jobID: String(id), jobName: job.name, repository: repository,
            enqueuedAt: PipelineParsing.date(job.createdAt), startedAt: startedAt, completedAt: completedAt)
        return ForgeFinishedJob(
            correlation: correlation,
            outcome: JobOutcome(
                result: JobOutcome.result(giteaStatus: job.conclusion ?? job.status), startedAt: startedAt,
                completedAt: completedAt, steps: steps))
    }
}
