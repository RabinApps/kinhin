import Foundation
import Synchronization

// MARK: - Live pipeline lookup

extension FleetEngine {
    /// The pipeline the VM `vmID` is running (its jobs and their steps), or
    /// nil when it runs no job or its forge can't tell.
    ///
    /// Throws `EngineError.unknownVM` for an id that is not in the store. A
    /// VM with several runners (`runners_per_vm`) answers with the first
    /// runner that has a job.
    public func pipelineDetail(vmID: String) async throws -> PipelineDetail? {
        try await rawPipelineDetail(vmID: vmID).map { estimatedPipelineDetail($0, vmID: vmID) }
    }

    /// The forge or streamed pipeline without ETA enrichment, for callers
    /// that only need job and step identity (such as log lookup).
    private func rawPipelineDetail(vmID: String) async throws -> PipelineDetail? {
        if let forge = try await forgePipelineDetail(vmID: vmID) { return forge }
        return streamedOnlyDetail(vmID: vmID)
    }

    /// A one-job pipeline for a busy VM whose forge can say nothing about its job (the task list of an older
    /// Gitea names no runner) but whose output is streaming from inside the instance, so the pane has a job to
    /// open and show that output under.
    func streamedOnlyDetail(vmID: String) -> PipelineDetail? {
        guard let record = store.all.first(where: { $0.id == vmID }), record.phase == .busy || record.job != nil,
            let platform = record.platform, let forge = forges[platform],
            guestLogs.existing(for: vmID)?.text(currentOnly: false) != nil
        else { return nil }
        let name = record.job ?? "Job"
        return PipelineDetail(
            forge: forge.id, title: name, repository: record.repos?.first, state: .running,
            jobs: [PipelineJob(id: "streamed", name: name, state: .running, isCurrent: true)], granularity: .job)
    }

    private func forgePipelineDetail(vmID: String) async throws -> PipelineDetail? {
        guard VMRecord.isValidID(vmID), let record = store.all.first(where: { $0.id == vmID }) else {
            throw EngineError.unknownVM(vmID)
        }
        guard record.phase == .busy || record.job != nil else { return nil }
        guard let platform = record.platform, let forge = forges[platform] else { return nil }
        if let cached = pipelineCache.value(for: vmID) { return cached.detail }
        if let limit = forge.rateLimit, limit.isLow { return pipelineCache.value(for: vmID, ignoringAge: true)?.detail }
        let repository = record.repos?.first
        var found: PipelineDetail?
        for runnerName in runnerNames(of: record) {
            if let detail = try await forge.pipelineDetail(runnerName: runnerName, repository: repository) {
                found = detail
                break
            }
        }
        pipelineCache.store(found, for: vmID)
        return found
    }

    /// The output of one step (or, with no `stepIndex`, the whole job) of the
    /// pipeline `vmID` is running, or nil when the VM runs no job or its forge
    /// can't provide output. `jobID` and `stepIndex` come from `pipelineDetail`.
    ///
    /// Throws `EngineError.unknownVM` for an id not in the store and
    /// `unknownPipelineJob` for a job (or step position) the pipeline lacks.
    public func pipelineLog(vmID: String, jobID: String, stepIndex: Int?) async throws -> PipelineLog? {
        guard let detail = try await rawPipelineDetail(vmID: vmID) else { return nil }
        guard let job = detail.jobs.first(where: { $0.id == jobID }) else {
            throw EngineError.unknownPipelineJob(jobID)
        }
        var step: PipelineStep?
        if let stepIndex {
            guard job.steps.indices.contains(stepIndex) else { throw EngineError.unknownPipelineJob(jobID) }
            step = job.steps[stepIndex]
        }
        guard let record = store.all.first(where: { $0.id == vmID }), let platform = record.platform,
            let forge = forges[platform]
        else { return nil }
        // A forge that answers with an empty log (its job just started) has nothing to show yet either.
        if let remote = try await forge.pipelineLog(job: job, step: step), !remote.text.isEmpty { return remote }
        return liveLog(vmID: vmID, job: job, step: step)
    }

    /// The output streamed from inside the instance, for when the forge has none yet (GitHub publishes a job's
    /// log only after the job ends; Gitea has no log API). A running step shows the step running now; any other
    /// step, or the whole job, shows everything that runner has streamed so far, since a finished step's page
    /// cannot be matched to it reliably.
    func liveLog(vmID: String, job: PipelineJob, step: PipelineStep?) -> PipelineLog? {
        // Only the output of the runner executing this job: another job of the same run runs elsewhere, and the
        // runners sharing a VM write separate pages.
        guard job.state == .running, let runner = liveRunner(vmID: vmID, job: job),
            let buffer = guestLogs.existing(for: vmID)
        else { return nil }
        let currentStep = step?.state == .running
        // Pages are stamped when they reach this host, so only the host's and the forge's clocks have to agree. The
        // forge's start time is truncated to the second, and a page of the previous job can be written right up to
        // the new job's start, so there is no allowance in the early direction: a page of the new job that is hidden
        // for a moment shows on its next write, while an earlier job's page shown under the new one is wrong output.
        let since = job.startedAt
        guard let raw = buffer.text(runner: runner, since: since, currentOnly: currentStep) else { return nil }
        let cleaned = PipelineLogText.clean(raw)
        return PipelineLog(text: cleaned.text, scope: currentStep ? .step : .job, truncated: cleaned.truncated)
    }

    /// Which of the VM's runners (1-based, the order of `runnerNames(of:)`) executes `job`, or nil when it is not
    /// one of this VM's. The forge names the runner when it can; otherwise the job flagged as this VM's is the
    /// only runner's job, and with several runners it cannot be told which.
    func liveRunner(vmID: String, job: PipelineJob) -> Int? {
        let count = runnerCount(of: vmID)
        guard let name = job.runnerName else { return job.isCurrent && count == 1 ? 1 : nil }
        if count == 1 { return name == vmID ? 1 : nil }
        return (1...count).first { name == "\(vmID)-r\($0)" }
    }

    /// The runner names a VM registered: its own id, or `<id>-rN` per runner.
    func runnerNames(of record: VMRecord) -> [String] {
        let count = max(1, record.runners ?? config.runnersPerVM)
        return count == 1 ? [record.id] : (1...count).map { "\(record.id)-r\($0)" }
    }
}

// MARK: - Cache

final class PipelineDetailCache: Sendable {
    struct Entry: Sendable {
        let detail: PipelineDetail?
        let fetched: Date
    }

    private let entries = Mutex<[String: Entry]>([:])
    let ttl: TimeInterval

    init(ttl: TimeInterval = 2) {
        self.ttl = ttl
    }

    // / The cached entry for `id`, nil when absent or older than the TTL.
    func value(for id: String, ignoringAge: Bool = false, now: Date = Date()) -> Entry? {
        guard let entry = entries.withLock({ $0[id] }) else { return nil }
        return ignoringAge || now.timeIntervalSince(entry.fetched) < ttl ? entry : nil
    }

    func store(_ detail: PipelineDetail?, for id: String, now: Date = Date()) {
        entries.withLock {
            $0[id] = Entry(detail: detail, fetched: now)
            // Bounded: drop entries long past their use.
            if $0.count > 64 { $0 = $0.filter { now.timeIntervalSince($0.value.fetched) < 60 } }
        }
    }
}
