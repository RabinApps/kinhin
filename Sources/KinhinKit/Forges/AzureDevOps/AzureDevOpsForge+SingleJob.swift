import Synchronization

// MARK: - Single-job agents (`isolation: strict`)

extension AzureDevOpsForge {
    /// A job can read its agent's credentials and start a second listener with them. A `strict` agent is therefore
    /// disabled as soon as it is seen running its job, which carries on, and deleted, revoking the credentials, once
    /// it has no job. The job itself waits in the guest until the agent is disabled (`closeRunnerHoldingJob`).
    func retireSingleJobRunners(_ runners: [ForgeRunner]) async -> Set<String> {
        let wanted = Set(runners.compactMap { Int($0.id) })
        guard !wanted.isEmpty else { return [] }
        var gone: Set<String> = []
        do {
            let agents = try await agentList.elements { try await client.listAgents(pool: pool) }
            for agent in agents where wanted.contains(agent.id) {
                if agent.busy {
                    guard agent.enabled != false else { continue }
                    if agent.lastCompletedRequest != nil {
                        Log.warn(name, "single-job agent \(agent.name) was given a second job")
                    }
                    try await client.disableAgent(pool: pool, id: agent.id)
                    agentList.invalidate()
                } else if agent.enabled == false || agent.lastCompletedRequest != nil {
                    try await deleteRunner(id: String(agent.id))
                    retired.insert(agent.name)
                    gone.insert(String(agent.id))
                }
            }
        } catch {
            // The next observation tries again.
            Log.warn(name, "could not retire a single-job agent: \(error.localizedDescription)")
        }
        return gone
    }

    func runnersReportedFinished(_ names: [String]) async -> Set<String> { retired.among(names) }
}

// MARK: - Held jobs

extension AzureDevOpsForge: ForgeWithHeldJobs {
    /// Disabling is what closes the agent: its own credential cannot enable it again, a disabled agent is given no job,
    /// and the one it has carries on (`AzureAgentCredentialTests`).
    func closeRunnerHoldingJob(named runnerName: String) async throws -> HeldJobState {
        func read() async throws -> AzureDevOpsAgent? {
            try await client.listAgents(pool: pool).first { $0.name == runnerName }
        }
        guard var agent = try await read(), agent.busy else { return .open }
        if agent.enabled != false {
            try await client.disableAgent(pool: pool, id: agent.id)
            agentList.invalidate()
            guard let confirmed = try await read() else { return .open }
            agent = confirmed
        }
        guard agent.lastCompletedRequest == nil else { return .secondJob }
        return agent.busy && agent.enabled == false ? .closed : .open
    }

    var releaseHeldJobScript: String { RunnerBootstrap.azureReleaseScript }
    var notHeldExit: Int32 { RunnerBootstrap.azureNotHeldExit }
}

// MARK: - Retired agents

/// The names of the single-job agents deleted after their job.
final class RetiredAgents: Sendable {
    private let names = Mutex(Set<String>())

    func insert(_ name: String) {
        names.withLock { _ = $0.insert(name) }
    }

    func among(_ candidates: [String]) -> Set<String> {
        names.withLock { $0.intersection(candidates) }
    }
}

/// The last finished job of each agent kinhin deleted, by request id and by agent name. A few hundred at most: each
/// entry is one job, and the oldest are dropped.
final class FinishedRequests: Sendable {
    private struct Entry: Sendable {
        let request: Int64
        let agent: String
        let outcome: JobOutcome
    }

    private let entries = Mutex([Entry]())
    private static let limit = 256

    func remember(_ request: AzureDevOpsAgent.RequestRef, agent: String) {
        let outcome = JobOutcome(
            result: JobOutcome.result(azureResult: request.result), startedAt: PipelineParsing.date(request.assignTime),
            completedAt: PipelineParsing.date(request.finishTime))
        entries.withLock {
            $0.removeAll { $0.request == request.requestId }
            $0.append(Entry(request: request.requestId, agent: agent, outcome: outcome))
            if $0.count > Self.limit { $0.removeFirst($0.count - Self.limit) }
        }
    }

    func outcome(request: Int64) -> JobOutcome? {
        entries.withLock { $0.last { $0.request == request }?.outcome }
    }

    /// The agent named `vmID`, or `\(vmID)-rN` when the instance hosts several.
    func outcome(agent vmID: String) -> JobOutcome? {
        entries.withLock { $0.last { $0.agent == vmID || $0.agent.hasPrefix("\(vmID)-r") }?.outcome }
    }
}
