import Foundation

// MARK: - Queue actions (requeue / skip)

extension GitHubClient {
    /// The repository a queued run belongs to, or nil when the run must be left alone. Org scope fans out per
    /// repository, so the scoped runs endpoint answers instead of the job payload. Only runs that are wholly waiting
    /// resolve: GitHub reports a run `queued` while some of its jobs are already `in_progress`, and an `in_progress`
    /// run can still have queued siblings that `queuedJobs` counts. Cancelling either kills the running jobs, so a run
    /// with a job in progress is never touched. (A job can still start between this check and the cancel call; GitHub
    /// offers no atomic "cancel only if nothing started".)
    func runRepository(for id: Int) async throws -> String? {
        let runs = try await runs(status: "queued")
        guard let run = runs.first(where: { $0.id == id }) else { return nil }
        let jobs = try await fetchJobs(runID: id, repository: run.scopedRepository)
        if jobs.contains(where: { $0.status == "in_progress" }) { return nil }
        return run.attributedRepository ?? (credentials.isOrgScope ? nil : credentials.scope)
    }

    /// Cancel the queued workflow runs `ids`. False when any run was left alone: it is not queued any more, or a
    /// job in it is running. A request GitHub rejects throws.
    public func cancelWorkflowRun(ids: [Int]) async throws -> Bool {
        try await forEachRun(ids) { try await self.cancelWorkflowRun(id: $0) }
    }

    /// Skip the queued workflow runs `ids`. GitHub has no "skip a queued run" call (a run cannot be disabled, only a
    /// workflow can), so skipping cancels the run: its jobs never run. Same result and errors as `cancelWorkflowRun`.
    public func skipWorkflowRun(ids: [Int]) async throws -> Bool {
        try await forEachRun(ids) { try await self.cancelWorkflowRun(id: $0) }
    }

    /// Requeue the queued workflow runs `ids`: cancel each, wait until GitHub reports it `completed` (a run that is
    /// still cancelling cannot be rerun), then rerun it, which queues fresh jobs. False when any run was left alone
    /// (see `runRepository`); a rejected call, or a run still cancelling after `maxCancelPolls` reads, throws.
    public func requeueWorkflowRun(ids: [Int]) async throws -> Bool {
        try await forEachRun(ids) { try await self.requeueWorkflowRun(id: $0) }
    }

    private func forEachRun(_ ids: [Int], _ action: @escaping @Sendable (Int) async throws -> Bool) async throws -> Bool
    {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for id in ids {
                group.addTask { try await action(id) }
            }
            var allOk = true
            for try await ok in group {
                if !ok { allOk = false }
            }
            return allOk
        }
    }

    func cancelWorkflowRun(id: Int) async throws -> Bool {
        guard let repository = try await runRepository(for: id) else { return false }
        try await cancel(run: id, repository: repository)
        return true
    }

    private func requeueWorkflowRun(id: Int) async throws -> Bool {
        guard let repository = try await runRepository(for: id) else { return false }
        try await cancel(run: id, repository: repository)
        try await waitUntilCompleted(run: id, repository: repository)
        _ = try await send(try request(method: "POST", path: "/repos/\(repository)/actions/runs/\(id)/rerun"))
        return true
    }

    private func cancel(run id: Int, repository: String) async throws {
        _ = try await send(try request(method: "POST", path: "/repos/\(repository)/actions/runs/\(id)/cancel"))
    }

    /// Read the run until it is `completed`, at most `maxCancelPolls` times, `cancelPollInterval` apart.
    private func waitUntilCompleted(run id: Int, repository: String) async throws {
        struct RunState: Decodable { let status: String }
        for attempt in 0..<maxCancelPolls {
            let (data, _) = try await send(try request(method: "GET", path: "/repos/\(repository)/actions/runs/\(id)"))
            let state: RunState
            do {
                state = try JSONDecoder().decode(RunState.self, from: data)
            } catch {
                throw GitHubError.decoding("workflow run \(id) has no status: \(error.localizedDescription)")
            }
            if state.status == "completed" { return }
            if attempt + 1 < maxCancelPolls { try await Task.sleep(for: cancelPollInterval) }
        }
        throw GitHubError.queueActionTimedOut(runID: id)
    }
}
