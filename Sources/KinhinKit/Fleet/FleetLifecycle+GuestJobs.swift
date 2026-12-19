import Foundation

// FleetEngine — telling a runner that has worked from one that has only waited (`ForgeWithGuestJobs`).
extension FleetEngine {
    enum IdleVerdict: Equatable {
        /// Its job is done; what the guest knows about it.
        case finished(JobOutcome?)
        /// It never had a job and the fleet's floors need it.
        case keep
        /// It never had a job and nothing needs it.
        case surplus
    }

    /// What to do with `id`, whose runners have been idle for the grace period. Bitbucket fails a step at once when no
    /// matching runner is online, so an unused runner the floors ask for stays rather than being cloned again. A forge
    /// that cannot tell, or a guest that cannot be read, counts as finished.
    func idleVerdict(of id: String, forge: Forge) async throws -> IdleVerdict {
        guard let forge = forge as? any ForgeWithGuestJobs, let record = store.all.first(where: { $0.id == id })
        else { return .finished(nil) }
        let jobs: GuestJobs
        do {
            let runners = Self.runnerNames(for: id, count: runnerCount(of: id))
            let result = try await runtime(for: record).execRegistration(
                id, ip: record.ip, forge.guestJobsScript(runners: runners), timeout: 30)
            guard result.succeeded, let read = forge.guestJobs(from: result.stdout) else {
                Log.warn(id, "no runner log to read; treating its job as done")
                return .finished(nil)
            }
            jobs = read
        } catch let error where !(error is CancellationError) && !Task.isCancelled {
            Log.warn(id, "could not read the runner's log; treating its job as done: \(error.localizedDescription)")
            return .finished(nil)
        }
        if jobs.ranJob { return .finished(jobs.lastOutcome) }
        let stopping = runState.withLock { $0.paused || $0.draining }
        return stopping || idleReclaimCandidates().contains { $0.id == id } ? .surplus : .keep
    }

    /// Whether `id`, whose job is done, stays online until its replacement is. Bitbucket fails a step at once when no
    /// matching runner is online, so deleting first would leave a gap with every job. Marks the record as retiring,
    /// which has the next pass start the replacement. False when another runner already covers for it, when nothing
    /// will replace it (no floor asks for one, or there is no room), and once a start should long have succeeded.
    func awaitsReplacement(_ id: String, forge: Forge, since: Date) async throws -> Bool {
        guard forge is any ForgeWithGuestJobs, !runState.withLock({ $0.paused || $0.draining }),
            let record = store.all.first(where: { $0.id == id })
        else { return false }
        let limit = TimeInterval(config.vmBootTimeout) + watchdog.registrationGrace.timeInterval
        guard Date().timeIntervalSince(since) < limit else {
            Log.warn(id, "no replacement came online in \(Int(limit))s; deleting it without one")
            return false
        }
        if record.retiring != true {
            updateRecord(id) { $0.retiring = true }
            pollSoon()
        }
        let input = scalePlanInput(demand: Demand(), attached: [forge])
        let key = ScalePlan.idleKey(of: record, input: input)
        let others = store.all.filter {
            $0.id != id && $0.phase.isActive && $0.phase != .warm && $0.pooled != true && $0.retiring != true
                && $0.platform == record.platform && ScalePlan.idleKey(of: $0, input: input) == key
        }
        if !others.isEmpty {
            do {
                let online = Set(try await runnerDirectory.freshRunners(of: forge).filter(\.online).map(\.name))
                return !others.contains { other in
                    Self.runnerNames(for: other.id, count: runnerCount(of: other.id)).contains(where: online.contains)
                }
            } catch let error where !(error is CancellationError) && !Task.isCancelled {
                Log.warn(id, "\(forge.name) runner list failed; retrying: \(error.localizedDescription)")
                return true
            }
        }
        // A runtime backing off after failed starts gets its replacement later.
        if input.heldRuntimes.contains(key.runtime) { return true }
        return ScalePlan.make(input).slots.contains {
            $0.account == record.platform
                && ScalePlan.idleKey(of: ScalePlan.simulated($0, id: "replacement"), input: input) == key
        }
    }
}
