import Foundation

// MARK: - A finished job's verdict (telemetry)

extension AzureDevOpsForge {
    /// The finished request's verdict and times: the deleted agent's last completed request when kinhin remembered it,
    /// else the pool's request list (which, live, lists no finished request). The step list is the build timeline's,
    /// which kinhin does not read for telemetry.
    func jobOutcome(for correlation: JobCorrelation) async throws -> JobOutcome? {
        guard let requestID = correlation.jobID.flatMap(Int64.init) else { return nil }
        if let known = finished.outcome(request: requestID) { return known }
        let recent = try await client.recentJobRequests(pool: pool)
        guard let request = recent.first(where: { $0.requestId == requestID }) else { return nil }
        guard request.isFinished else { return JobOutcome() }
        return JobOutcome(
            result: JobOutcome.result(azureResult: request.result), startedAt: PipelineParsing.date(request.assignTime),
            completedAt: PipelineParsing.date(request.finishTime))
    }

    /// The verdict of the job `vmID`'s agent ran, for a job kinhin never saw running (it started and finished between
    /// two polls, so no request id was recorded). The agent is named after the instance, or `\(vmID)-rN` when it hosts
    /// several; the newest finished request reserved for one of them is the job. Nil when none is listed.
    func jobOutcome(forVM vmID: String) async throws -> JobOutcome? {
        if let known = finished.outcome(agent: vmID) { return known }
        let recent = try await client.recentJobRequests(pool: pool)
        let ran = recent.filter { request in
            guard let name = request.reservedAgent?.name else { return false }
            return name == vmID || name.hasPrefix("\(vmID)-r")
        }
        guard let request = ran.max(by: { $0.requestId < $1.requestId }) else { return nil }
        guard request.isFinished else { return JobOutcome() }
        return JobOutcome(
            result: JobOutcome.result(azureResult: request.result), startedAt: PipelineParsing.date(request.assignTime),
            completedAt: PipelineParsing.date(request.finishTime))
    }
}
