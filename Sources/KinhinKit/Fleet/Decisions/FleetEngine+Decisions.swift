import Foundation

// FleetEngine — what it hands its `DecisionRecorder`. Every call does nothing without one.
extension FleetEngine {
    /// Records the queues a pass read, and where each waiting job is to run. `jobs` holds nil for an account whose forge
    /// did not answer; `resolved` has the jobs after `placement:` gave them a target.
    func recordQueue(
        _ forges: [Forge], jobs: [[ForgeJob]?], placed: [FleetJobsReport.Entry],
        resolved: [(account: String, jobs: [ForgeJob])], routerState: Router.Snapshot
    ) {
        guard let decisions else { return }
        var pools: [String: String] = [:]
        for (account, jobs) in resolved {
            for job in jobs where routerState.model.runtime(for: job) == .appleContainer {
                pools[job.queueKey(account: account)] = routerState.model.containerPools.pool(for: job.labels)?.name
            }
        }
        let places = placed.map { entry -> QueueTrace.Place in
            let pool = entry.id.flatMap { pools[$0] }
            let image = entry.image == routerState.baseImage ? nil : entry.image
            let refused = entry.pool.flatMap(RuntimeID.init(rawValue:)).flatMap {
                refusal(runtime: $0, pool: pool, image: image, account: entry.forge)
            }
            return .init(entry, pool: pool, refused: refused)
        }
        decisions.queue(
            zip(forges, jobs).map { forge, jobs in
                .init(forge, refused: strictForgeRefusal(account: forge.account)?.localizedDescription, jobs: jobs)
            }, pins: queuePins.withLock { $0 }, placed: places)
    }

    /// Records each slot in `planned` that is not in `allowed`, with why its account may not use it.
    func recordRefusals(_ planned: [ScalePlan.Slot], allowed: [ScalePlan.Slot]) {
        guard let decisions, planned != allowed else { return }
        for slot in planned {
            let account = slot.account.isEmpty ? nil : slot.account
            if let detail = refusal(runtime: slot.runtime, pool: slot.pool, image: slot.image, account: account) {
                decisions.refuse(slot, detail: detail)
            }
        }
    }

    private func refusal(runtime: RuntimeID, pool: String?, image: String?, account: String?) -> String? {
        if let refusal = strictRefusal(runtime: runtime, pool: pool, image: image, account: account) {
            return refusal.localizedDescription
        }
        return runtime == .host && refusesHost(account: account) ? "a host runner serves one repository only" : nil
    }

    /// Records an instance that starts.
    func recordStart(_ record: VMRecord, idle: Bool = false) {
        guard let decisions else { return }
        decisions.start(record, idle: idle, labels: poolLabels(for: record))
    }
}
