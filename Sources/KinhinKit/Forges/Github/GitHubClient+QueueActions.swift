import Foundation

// MARK: - Queue actions (requeue / skip)

extension GitHubClient {
    /// The repository a queued run belongs to, or nil when the run can't be
    /// read. Org scope fans out per repository, so the scoped runs endpoint
    /// answers instead of the job payload. Only fully queued runs resolve:
    /// cancelling or skipping an `in_progress` run (one with queued siblings
    /// that `queuedJobs` still counts) would kill its running jobs, so those
    /// are left alone.
    func runRepository(for id: Int) async throws -> String? {
        let runs = try await runs(status: "queued")
        guard let run = runs.first(where: { $0.id == id }) else { return nil }
        return run.attributedRepository
    }

    /// Cancel the queued workflow runs `ids` (their jobs are re-queued
    /// downstream). False when any run is not found or the caller cannot
    /// cancel it.
    public func cancelWorkflowRun(ids: [Int]) async throws -> Bool {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for id in ids {
                group.addTask { try await self.cancelWorkflowRun(id: id) }
            }
            var allOk = true
            for try await ok in group {
                if !ok { allOk = false }
            }
            return allOk
        }
    }

    /// Mark the queued workflow runs `ids` as skipped (their jobs are dropped).
    /// False when any run is not found or the caller cannot skip it.
    public func skipWorkflowRun(ids: [Int]) async throws -> Bool {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for id in ids {
                group.addTask { try await self.skipWorkflowRun(id: id) }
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
        let req = try request(method: "POST", path: "/repos/\(repository)/actions/runs/\(id)/cancel")
        do {
            let (_, _) = try await send(req)
            return true
        } catch GitHubError.notFound {
            return false
        }
    }

    func skipWorkflowRun(id: Int) async throws -> Bool {
        guard let repository = try await runRepository(for: id) else { return false }
        let req = try request(method: "POST", path: "/repos/\(repository)/actions/runs/\(id)/disable")
        do {
            let (_, _) = try await send(req)
            return true
        } catch GitHubError.notFound {
            return false
        }
    }
}
