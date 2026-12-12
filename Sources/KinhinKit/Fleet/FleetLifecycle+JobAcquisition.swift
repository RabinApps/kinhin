import Foundation

// FleetEngine — runners that register for one job (`ForgeWithJobAcquisition`).
//
// Such a runner cannot register and then wait, so the instance waits instead: booted, `ready` and unregistered, it is
// an idle runner to the scale plan (a floor keeps it, a surplus one is scaled down) until a job is there to take.
extension FleetEngine {
    /// Whether `account`'s runners each register for one job: a Buildkite account under `strict`.
    func acquiresPerJob(account: String?) -> Bool {
        guard let account, let entry = config.accounts.first(where: { $0.name == account }), entry.forge == .buildkite
        else { return false }
        return Self.requiredMode(config: config, account: account) == .strict
    }

    /// The job `id`'s runner registers for, waiting until there is one; nil when its forge or mode does not work
    /// that way.
    func acquireJobIfNeeded(id: String, forge: Forge, labels: [String]?) async throws -> JobAcquisition? {
        guard let forge = forge as? any ForgeWithJobAcquisition else { return nil }
        let record = store.all.first { $0.id == id }
        let strict =
            acquiresPerJob(account: forge.account)
            || record.map { $0.runtimeID != .host && Self.builtMode($0) == .strict } ?? false
        guard strict else { return nil }
        var waiting = false
        var lastLivenessCheck = ContinuousClock.now
        var deadChecks = 0
        while true {
            try Task.checkCancellation()
            do {
                if let acquisition = try await forge.acquireJob(runnerName: id, labels: labels) {
                    updateRecord(id) {
                        $0.phase = .registering
                        $0.awaitingJob = nil
                    }
                    return acquisition
                }
            } catch let error where !(error is CancellationError) && !Task.isCancelled {
                Log.warn(id, "could not take a \(forge.name) job; retrying: \(error.localizedDescription)")
            }
            try Task.checkCancellation()
            if !waiting {
                waiting = true
                Log.info(id, "waiting for a \(forge.name) job to register for")
                updateRecord(id) {
                    $0.phase = .ready
                    $0.awaitingJob = true
                }
            }
            // No exit watch yet, so a dead instance is noticed here.
            if ContinuousClock.now - lastLivenessCheck >= watchdog.livenessInterval {
                lastLivenessCheck = ContinuousClock.now
                switch await liveness(of: id) {
                case .alive: deadChecks = 0
                case .unknown: break
                case .dead:
                    deadChecks += 1
                    if deadChecks >= watchdog.livenessMisses {
                        throw EngineError.registrationFailed(vm: id, stderr: "the instance stopped while waiting")
                    }
                }
            }
            try await Task.sleep(for: exitWatchInterval)
        }
    }
}
