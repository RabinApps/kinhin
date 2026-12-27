import Foundation

// MARK: - Finished-job history (ETA rebuild)

extension BitbucketClient {
    /// Recent completed steps of successful pipelines finished since `since`,
    /// newest first, at most `limit`, for rebuilding ETA history.
    ///
    /// Bitbucket's pipeline list filters by `status=PASSED` and sorts newest
    /// first; a successful pipeline's steps carry step-level start and finish
    /// times and results. A workspace reads its recently active repositories
    /// (bounded like demand reads); a repository reads its one repository.
    /// Repositories the token cannot read are skipped.
    func finishedSteps(scope: BitbucketScope, since: Date, limit: Int) async throws -> [ForgeFinishedJob] {
        guard limit > 0 else { return [] }
        let repos = try await historyRepositories(scope: scope)
        var found: [ForgeFinishedJob] = []
        var seen = Set<String>()
        for repo in repos {
            if found.count >= limit { break }
            do {
                let pipelines = try await recentPipelines(repository: repo)
                for pipeline in pipelines.prefix(Self.historyPipelinesPerRepository) {
                    if found.count >= limit { break }
                    guard pipeline.stateName == "COMPLETED" else { continue }
                    if let completed = PipelineParsing.date(pipeline.completedOn), completed < since { continue }
                    if pipeline.completedOn == nil,
                        let created = PipelineParsing.date(pipeline.createdOn),
                        created < since
                    {
                        continue
                    }
                    let steps = try await pipelineSteps(repository: repo, pipeline: pipeline.uuid)
                    for step in steps {
                        guard let job = Self.finishedStep(step, pipeline: pipeline, repository: repo),
                            let completed = job.outcome.completedAt, completed >= since
                        else { continue }
                        if let id = job.correlation.jobID, seen.insert(id).inserted {
                            found.append(job)
                        }
                    }
                }
            } catch let error as ForgeAPIError {
                switch error {
                case .notFound, .forbidden:
                    Log.warn("bitbucket", "skipping finished history of \(repo): \(error.localizedDescription)")
                default:
                    throw error
                }
            }
        }
        found.sort { ($0.outcome.completedAt ?? .distantPast) > ($1.outcome.completedAt ?? .distantPast) }
        return Array(found.prefix(limit))
    }

    private static let historyPipelinesPerRepository = 5
    private static let historyRepositoryLimit = 20

    private func historyRepositories(scope: BitbucketScope) async throws -> [String] {
        switch scope {
        case .workspace:
            return Array(try await activeRepositories(scope: scope).prefix(Self.historyRepositoryLimit))
        case .repository:
            return [scope.description]
        }
    }

    /// Up to one page of the repository's newest successful pipelines.
    private func recentPipelines(repository: String) async throws -> [BitbucketPipeline] {
        let pageURL = try url(
            "/2.0/repositories/\(repository)/pipelines/",
            [
                URLQueryItem(name: "status", value: "PASSED"),
                URLQueryItem(name: "sort", value: "-created_on"),
                URLQueryItem(name: "pagelen", value: "100"),
            ])
        return try await page(BitbucketPipeline.self, pageURL, what: "pipelines")
    }

    /// One page of a pipeline's steps (the step list is small).
    private func pipelineSteps(repository: String, pipeline: String) async throws -> [BitbucketStep] {
        let pageURL = try url(
            "/2.0/repositories/\(repository)/pipelines/\(pipeline)/steps",
            [URLQueryItem(name: "pagelen", value: "100")])
        return try await page(BitbucketStep.self, pageURL, what: "steps")
    }

    private func page<T: Decodable>(_ type: T.Type, _ pageURL: URL, what: String) async throws -> [T] {
        let (data, _) = try await send("GET", pageURL.absoluteString)
        do {
            return try JSONDecoder().decode(HistoryPage<T>.self, from: data).values
        } catch {
            throw ForgeAPIError.decoding(forge: .bitbucket, what: "\(what): \(error.localizedDescription)")
        }
    }

    private static func finishedStep(
        _ step: BitbucketStep, pipeline: BitbucketPipeline, repository: String
    ) -> ForgeFinishedJob? {
        guard step.stateName == "COMPLETED",
            let started = PipelineParsing.date(step.startedOn),
            let completed = PipelineParsing.date(step.completedOn)
        else { return nil }
        let result: JobOutcome.Result?
        switch step.resultName ?? "" {
        case "SUCCESSFUL": result = .success
        case "FAILED", "ERROR", "EXPIRED": result = .failure
        case "STOPPED": result = .cancellation
        case "SKIPPED", "NOT_RUN": result = .skip
        default: result = nil
        }
        let correlation = JobCorrelation(
            runID: pipeline.uuid, jobID: step.uuid, jobName: step.name ?? step.uuid, repository: repository,
            enqueuedAt: PipelineParsing.date(pipeline.createdOn), startedAt: started, completedAt: completed)
        return ForgeFinishedJob(
            correlation: correlation,
            outcome: JobOutcome(result: result, startedAt: started, completedAt: completed))
    }
}

private struct HistoryPage<T: Decodable>: Decodable {
    let values: [T]
}
