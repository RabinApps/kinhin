import Foundation

// FleetEngine — jobs held in the guest until their runner is closed to others (`ForgeWithHeldJobs`).
extension FleetEngine {
    enum HeldJobOutcome: Equatable {
        case released
        /// Nothing was let go; the job stays held and the next pass tries again.
        case waiting
        /// The job may be running with a credential that can take another: the instance has to go.
        case unsafe(String)
    }

    /// The forge whose jobs `id`'s runner holds, or nil when its jobs start at once.
    func heldJobForge(_ id: String, on forge: Forge) -> (any ForgeWithHeldJobs)? {
        isStrictSingleRunner(Self.runnerNames(for: id, count: runnerCount(of: id)))
            ? forge as? any ForgeWithHeldJobs : nil
    }

    /// Closes `id`'s busy runner on the forge and, once that is confirmed, lets its job run. Safe to repeat, also by a
    /// daemon that adopted the instance mid-job.
    func releaseHeldJob(id: String, forge: any ForgeWithHeldJobs) async throws -> HeldJobOutcome {
        guard let record = store.all.first(where: { $0.id == id }) else { return .waiting }
        do {
            switch try await forge.closeRunnerHoldingJob(named: id) {
            case .open: return .waiting
            case .secondJob: return .unsafe("its runner was given a second job")
            case .closed: break
            }
            try Task.checkCancellation()
            let result = try await runtime(for: record).execRegistration(
                id, ip: record.ip, forge.releaseHeldJobScript, timeout: 90)
            if result.succeeded {
                Log.info(id, "runner closed to other jobs; its job may run")
                return .released
            }
            if result.exitCode == forge.notHeldExit { return .unsafe("its runner did not hold the job") }
            Log.warn(id, "could not release the held job: exit \(result.exitCode) \(result.failureExcerpt)")
        } catch let error where !(error is CancellationError) && !Task.isCancelled {
            Log.warn(id, "could not release the held job; retrying: \(error.localizedDescription)")
        }
        return .waiting
    }
}
