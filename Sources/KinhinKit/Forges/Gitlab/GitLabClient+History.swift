import Foundation

// MARK: - Finished-job history (ETA rebuild)

extension GitLabClient {
    /// Recent successful jobs finished since `since`, newest first, at most
    /// `limit`, for rebuilding ETA history. A group skips projects it cannot
    /// read (the first error is rethrown only when every project failed); a
    /// single project propagates its errors.
    func finishedJobs(in scope: GitLabScope, since: Date, limit: Int) async throws -> [ForgeFinishedJob] {
        guard limit > 0 else { return [] }
        struct Job: Decodable {
            let id: Int
            let started_at: String?
            let finished_at: String?
            let pipeline: Pipeline?
            struct Pipeline: Decodable { let id: Int? }
        }
        let projects = Array(try await projects(in: scope).prefix(maxProjectsPerPoll))
        var found: [ForgeFinishedJob] = []
        var failures: [(project: String, error: any Error)] = []
        for project in projects {
            do {
                for page in 1...Self.maxJobPages {
                    let (data, _) = try await send(
                        "GET", "/projects/\(project.id)/jobs",
                        [
                            URLQueryItem(name: "scope[]", value: "success"),
                            URLQueryItem(name: "per_page", value: "\(Self.jobsPerPage)"),
                            URLQueryItem(name: "page", value: "\(page)"),
                        ])
                    let batch: [Job] = try decode(data, "jobs")
                    for job in batch {
                        guard let finished = PipelineParsing.date(job.finished_at), finished >= since else { continue }
                        let started = PipelineParsing.date(job.started_at)
                        let outcome = JobOutcome(result: .success, startedAt: started, completedAt: finished)
                        let correlation = JobCorrelation(
                            runID: job.pipeline?.id.map(String.init), jobID: String(job.id), repository: project.path,
                            startedAt: started, completedAt: finished)
                        found.append(ForgeFinishedJob(correlation: correlation, outcome: outcome))
                    }
                    if batch.count < Self.jobsPerPage { break }
                    if let oldest = batch.last, let ended = PipelineParsing.date(oldest.finished_at), ended < since {
                        break
                    }
                }
            } catch let error as ForgeAPIError
                where scope.isGroup && error != .unauthorized(forge: .gitlab)
            {
                Log.warn("gitlab", "skipping jobs of \(project.path): \(error.localizedDescription)")
                failures.append((project.path, error))
            }
        }
        if found.isEmpty, failures.count == projects.count, let first = failures.first {
            throw first.error
        }
        found.sort { ($0.outcome.completedAt ?? .distantPast) > ($1.outcome.completedAt ?? .distantPast) }
        return Array(found.prefix(limit))
    }
}
