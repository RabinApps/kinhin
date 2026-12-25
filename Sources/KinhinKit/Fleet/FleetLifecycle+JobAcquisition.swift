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
        // Errors in a row, and how long to sit out before the next try.
        var failures = 0
        var pause = exitWatchInterval * Self.acquirePollFactor
        // Of the `queue` kind, so webhooks that filter by kind get it; per pool, so one pool's success does not clear
        // another's failure.
        let alert = "queue:claim:\(forge.account):\((labels ?? []).joined(separator: ","))"
        do {
            while true {
                try Task.checkCancellation()
                do {
                    let acquired = try await forge.acquireJob(runnerName: id, labels: labels)
                    failures = 0
                    pause = exitWatchInterval * Self.acquirePollFactor
                    await statusBox.modify { $0.setAlert(alert, nil) }
                    if let acquisition = acquired {
                        updateRecord(id) {
                            $0.phase = .registering
                            $0.awaitingJob = nil
                        }
                        noteJobAssigned(id: id, jobID: acquisition.jobID, forge: forge)
                        return acquisition
                    }
                } catch let error where !(error is CancellationError) && !Task.isCancelled {
                    failures += 1
                    pause = min(pause * 2, exitWatchInterval * Self.acquireMaxFactor)
                    Log.warn(id, "could not take a \(forge.name) job; retrying: \(error.localizedDescription)")
                    if failures >= Self.acquireAlertAfter {
                        let message =
                            "cannot take \(forge.name) jobs for \(forge.account), so they wait: "
                            + error.localizedDescription
                        await statusBox.modify { $0.setAlert(alert, message) }
                    }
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
                try await Task.sleep(for: pause)
            }
        } catch {
            // Nothing asks for this instance any more; the next one that does raises it again.
            await statusBox.modify { $0.setAlert(alert, nil) }
            throw error
        }
    }

    /// In exit-watch intervals (one second in a real fleet): between two asks for a job, and at most after errors.
    private static let acquirePollFactor = 5
    private static let acquireMaxFactor = 60
    private static let acquireAlertAfter = 3
}
