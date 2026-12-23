import Foundation

// MARK: - Idle reclaim (host pressure, idleness and the reclaim the healing agent runs)

extension FleetEngine {
    /// Host CPU or RAM that has stayed over the threshold for the whole window. Each pass takes one host sample
    /// (the CPU reading is a delta since the previous pass, so the first pass reads nothing).
    func hostPressureSignals(now: Date) -> [HealingSignal] {
        let sustained = hostPressure.withLock { $0.record(hostUsage.sample(), now: now) }
        return sustained.sorted { $0.rawValue < $1.rawValue }.map { resource in
            let what = resource == .cpu ? "CPU" : "memory"
            return HealingSignal(
                kind: .hostPressure, subject: resource.rawValue,
                detail: "host \(what) has stayed above \(Int(HostPressureWindow.defaultThreshold))% for "
                    + "\(Int(HostPressureWindow.defaultWindow / 60)) minutes")
        }
    }

    /// A queue read older than this is not trusted as "empty": three polls at the slower of `poll_interval` and the
    /// idle cadence, so a long `poll_interval` does not make every read stale (and the reclaim impossible).
    static func queueFreshness(pollInterval: Int) -> TimeInterval {
        TimeInterval(3 * max(pollInterval, PollCadence.idleInterval))
    }

    /// Whether the fleet has no job, no queued work it can see, and no spawn or teardown in flight. A teardown that
    /// has failed does not count: it is retried every pass and may never succeed. `countingTeardowns: false` ignores
    /// teardowns altogether, for what only work should end (the idle episode, a reclaim already under way). A forge whose queue read
    /// failed, a queue read older than `queueFreshness`, or a configured account with no attached forge (whose queue
    /// is not read at all) counts as unknown, so it is never idle. A job the forge says is running on an instance
    /// counts as work even when its record reads `.ready` (a persistent runner stays `.ready` while it works).
    func fleetIsIdle(countingTeardowns: Bool = true) async -> Bool {
        let detached = forgeState.withLock { state in
            config.accounts.contains { state.byPlatform[$0.name] == nil }
        }
        guard !detached else { return false }
        let status = await statusBox.get()
        let queueFailed = (status.alerts ?? []).contains { $0.source.hasPrefix("queue:") }
        let freshness = Self.queueFreshness(pollInterval: config.pollInterval)
        let fresh = status.queuePolledAt.map { Date().timeIntervalSince($0) < freshness } ?? false
        let queued: Int? = queueFailed || !fresh ? nil : status.queuedJobs?.count
        let failed = deletes.withLock { $0.failed }
        let records = store.all.filter { $0.phase != .deleting || (countingTeardowns && !failed.contains($0.id)) }
        let running = records.filter { $0.job != nil || $0.runningJobs?.isEmpty == false }.count
        return FleetIdleness.isIdle(phases: records.map(\.phase), queuedJobs: queued, runningJobs: running)
    }

    /// Whether some instance is running a job right now: a `.busy` record, or one the forge attributes a job to.
    var workIsRunning: Bool {
        store.all.contains { $0.phase == .busy || $0.job != nil || $0.runningJobs?.isEmpty == false }
    }

    /// Whether host CPU or RAM is sustained over the threshold right now (warm top-up pauses while it is).
    var hostUnderPressure: Bool { hostPressure.withLock { !$0.sustained.isEmpty } }

    /// Whether the warm pool stays empty because the idle reclaim emptied it in this idle episode. The hold ends,
    /// and is forgotten, as soon as work returns; a teardown (the reclaim's own included) does not end it.
    func idleReclaimHolds() async -> Bool {
        guard idleReclaimed.withLock({ $0 }) else { return false }
        if await fleetIsIdle(countingTeardowns: false) { return true }
        idleReclaimed.withLock { $0 = false }
        return false
    }

    /// Takes one instance out of the pool for deletion, atomically: only a `.warm` or `.ready` record is moved to
    /// `.deleting`, so a concurrent `claimWarm` (which needs `.warm`) cannot claim it afterwards. Returns the phase
    /// it had, so a reclaim that does not go ahead can put it back; nil when nothing was reserved.
    func reserveForReclaim(_ id: String) -> VMPhase? {
        // Marked before the phase changes, so no reconcile pass can see `.deleting` for it without the mark.
        deletes.withLock { _ = $0.reclaiming.insert(id) }
        var previous: VMPhase?
        _ = store.update(id: id) { record in
            guard record.phase == .warm || record.phase == .ready else { return }
            previous = record.phase
            record.phase = .deleting
        }
        if previous == nil { releaseReclaim(id) }
        return previous
    }

    /// Hands an instance back to the reconcile pass once the reclaim is done with it.
    func releaseReclaim(_ id: String) {
        deletes.withLock { _ = $0.reclaiming.remove(id) }
    }

    /// Removes the forge registrations of `record`'s runners before its VM is torn down. Once a registration is gone
    /// the runner cannot be assigned a job, so the teardown no longer races an assignment. Only the record's own
    /// account is asked; a warm instance is never registered, and one bound to no account or to a detached forge has
    /// nothing a job could run on. A busy runner, or a list or first removal that fails, throws: `deleteVMRecord`'s own
    /// cleanup ignores failures, so it cannot be used here. A removal that fails after another succeeded throws
    /// `RegistrationClearance.partial`: the instance has lost a runner, so it must go rather than count as ready.
    func clearRegistrations(of record: VMRecord) async throws {
        guard record.phase != .warm, let account = record.platform,
            let forge = forgeState.withLock({ $0.byPlatform[account] })
        else { return }
        let id = record.id
        let runners = try await runnerDirectory.freshRunners(of: forge).filter {
            $0.name == id || $0.name.hasPrefix("\(id)-r")
        }
        if runners.contains(where: \.busy) { throw RegistrationClearance.busy }
        var deleted = false
        for runner in runners {
            do {
                try await forge.deleteRunner(id: runner.id)
            } catch let error where deleted && !(error is CancellationError) {
                throw RegistrationClearance.partial(error)
            }
            deleted = true
        }
    }

    /// The ready and warm instances the idle reclaim may remove: every warm one, and the ready ones above the plan's
    /// floors (`min_runners`, `min_idle`), so the reclaim never deletes what the next pass would clone again.
    func idleReclaimCandidates() -> [VMRecord] {
        let input = scalePlanInput(demand: Demand(), attached: [])
        let byID = Dictionary(input.records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ScalePlan.idleReclaimable(input).compactMap { byID[$0] }
    }

    /// Whether the idle reclaim would do anything now: the fleet is idle and has instances above its floors or
    /// leftover VMs. "Nothing to reclaim" is not worth an attempt (or a journal entry).
    func idleReclaimCanAct() async -> Bool {
        guard await fleetIsIdle() else { return false }
        if !idleReclaimCandidates().isEmpty { return true }
        return await !leftoverVMs().isEmpty
    }

    /// The delete reason the reclaim records for what triggered it: host pressure on `resource` ("cpu" or "memory"),
    /// or (nil) the fleet staying idle past its grace period.
    static func idleReclaimReason(_ resource: String?) -> String {
        switch resource {
        case HostPressureWindow.Resource.cpu.rawValue: return "healing: host CPU pressure while the fleet is idle"
        case HostPressureWindow.Resource.memory.rawValue: return "healing: host memory pressure while the fleet is idle"
        default: return "healing: the fleet stayed idle past healing.idle_grace"
        }
    }

    /// The fleet has stayed idle for `healing.idle_grace` seconds and has idle instances or leftover VMs to reclaim.
    /// Raised only while the fleet stays idle: the idle clock restarts the moment work returns, and the signal's
    /// budget clears with it (the healing agent forgets a pair whose problem is no longer live). Once nothing is
    /// left to reclaim the clock restarts too, so instances that appear later are not reclaimed at once by an episode
    /// whose grace period (and reclaim) already ran. A teardown in flight holds the signal back without restarting
    /// the clock.
    func fleetIdleSignal(now: Date) async -> HealingSignal? {
        let grace = config.healing.idleGrace
        guard config.healing.idleReclaim != .off, await fleetIsIdle(countingTeardowns: false) else {
            idleSince.withLock { $0 = nil }
            idleReclaimed.withLock { $0 = false }
            return nil
        }
        let since = idleSince.withLock { state -> Date in
            if let state { return state }
            state = now
            return now
        }
        guard now.timeIntervalSince(since) >= TimeInterval(grace), await fleetIsIdle() else { return nil }
        // Instances the plan keeps as floors are not reclaimable: deleting them would only have them cloned again.
        if idleReclaimCandidates().isEmpty {
            guard await !leftoverVMs().isEmpty else {
                // Nothing to reclaim: this episode is done, and the next one starts its own grace period.
                idleSince.withLock { $0 = nil }
                return nil
            }
        }
        return HealingSignal(
            kind: .fleetIdle,
            detail: "the fleet has been idle for \(grace / 60) minute(s); idle instances can be reclaimed")
    }

    /// Tart VMs kinhin made that no record tracks: runners a previous daemon left behind. Only generated instance
    /// names count (`isGeneratedInstanceName`), so base and named images, benchmark VMs (`kinhin-bench-*`, which a
    /// benchmark in another process may be using) and anything named by hand are never included, and neither are
    /// image-bake scratch VMs: a bake can run in another process (`kinhin prepare`, the app) that this daemon cannot
    /// see, so a scratch VM may belong to a bake in progress. The next bake's own sweep and `kinhin cleanup` remove the
    /// ones a killed bake left.
    func leftoverVMs() async -> [String] {
        // A listing that fails means no leftovers this pass, which is the safe answer.
        let plan = try? await CleanupPlan.plan(
            targets: CleanupPlan.Targets(vms: true), tart: tart, baseImage: config.image,
            namedImages: config.images.map(\.name), cacheRoot: URL(fileURLWithPath: "/"))
        // Read after the listing: a record created while it ran tracks its VM, which is then not a leftover.
        let tracked = Set(store.all.map(\.id))
        // A VM of an outside runner is not in `vms`: its helper is stopped first, by the orphan sweep.
        return (plan?.vms ?? []).filter { name in
            Self.isGeneratedInstanceName(name) && !tracked.contains(name)
                && !name.hasPrefix(BenchmarkNaming.instancePrefix) && !name.hasPrefix(ImagePreparer.scratchPrefix)
        }
    }

    /// The idle reclaim: deletes every warm instance, the ready instances above the plan's floors (`min_runners`,
    /// `min_idle`; see `idleReclaimCandidates`), and any leftover VM no record tracks, but only while the fleet is
    /// idle: it does not start while a teardown is in flight, and once started only returning work stops it (its own
    /// deletes, and others', do not). Ready instances all get the scale-down forge re-check first, and any busy or unconfirmed one stops the
    /// whole reclaim before anything is deleted. Each instance is reserved, its forge registrations are removed, and
    /// only then is its VM torn down, with the fleet re-checked before each one. A fleet that is busy is deferred, not
    /// an attempt. `reason` is the delete reason recorded for each instance (see `idleReclaimReason`).
    func reclaimIdleInstances(reason: String = idleReclaimReason(nil)) async throws -> String {
        guard await fleetIsIdle() else {
            throw EngineError.healingDeferred("the fleet is busy; nothing reclaimed (retried after the cooldown)")
        }
        let candidates = idleReclaimCandidates()
        let leftovers = await leftoverVMs()
        guard !candidates.isEmpty || !leftovers.isEmpty else { return "no idle instances to reclaim" }
        for record in candidates where record.phase == .ready {
            guard await confirmIdleForScaleDown(record.id) else {
                // A cancelled forge read also reads as unconfirmed: the engine stopping is not a deferral.
                try Task.checkCancellation()
                throw EngineError.healingDeferred("a runner took a job during the reclaim; nothing reclaimed")
            }
        }
        try Task.checkCancellation()
        var removed: [String] = []
        var retained: [String] = []
        var busy = false
        // The warm pool is not refilled behind the reclaim's back while it runs, nor for the rest of the idle episode
        // once it removed something (see `idleReclaimHolds`).
        let alreadyHeld = idleReclaimed.withLock { held in
            defer { held = true }
            return held
        }
        defer {
            if removed.isEmpty, !alreadyHeld { idleReclaimed.withLock { $0 = false } }
        }
        for record in candidates {
            guard await fleetIsIdle(countingTeardowns: false) else { break }
            guard let previous = reserveForReclaim(record.id) else { continue }
            defer { releaseReclaim(record.id) }
            do {
                try await clearRegistrations(of: record)
            } catch RegistrationClearance.partial(let error) {
                // Some of its runners are already gone: putting it back would leave an instance that counts as ready
                // with a runner missing, so it is torn down like the rest.
                let failure = error.localizedDescription
                Log.warn(record.id, "removing: a runner registration could not be cleared (\(failure))")
            } catch RegistrationClearance.busy {
                // A runner took a job after its confirmation: keep it, and leave the rest of the pool alone.
                updateRecord(record.id) { $0.phase = .busy }
                busy = true
                break
            } catch let cancelled as CancellationError {
                updateRecord(record.id) { $0.phase = previous }
                throw cancelled
            } catch {
                Log.warn(record.id, "keeping: could not clear its runner registrations (\(error.localizedDescription))")
                updateRecord(record.id) { $0.phase = previous }
                retained.append(record.id)
                break
            }
            await deleteVMRecord(id: record.id, reason: reason)
            // An interrupted teardown leaves the record in `.deleting` for the reconcile pass: that is the engine
            // stopping, not an instance the reclaim failed to remove.
            try Task.checkCancellation()
            // A record still in the store after the teardown is one that could not be removed, not a reclaim.
            if store.all.contains(where: { $0.id == record.id }) {
                retained.append(record.id)
            } else {
                removed.append(record.id)
            }
        }
        // Leftover VMs have no record, so nothing else can be using them: stop and delete them like any VM.
        for vm in leftovers where !busy {
            guard await fleetIsIdle(countingTeardowns: false) else { break }
            // A record that took the name since the listing owns the VM now.
            guard !store.all.contains(where: { $0.id == vm }) else { continue }
            do {
                do {
                    try await tart.stop(name: vm)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // Not running (or already stopped) is what the delete wants, so a failed stop is ignored.
                }
                try await tart.delete(name: vm)
                removed.append(vm)
            } catch let cancelled as CancellationError {
                throw cancelled
            } catch {
                Log.warn(vm, "could not remove leftover VM (\(error.localizedDescription))")
                retained.append(vm)
            }
        }
        if !removed.isEmpty { pollSoon() }
        if !retained.isEmpty {
            throw EngineError.healingFailed(
                "could not remove \(retained.joined(separator: ", ")); removed \(removed.count) idle instance(s)")
        }
        if removed.isEmpty {
            if busy { throw EngineError.healingDeferred("a runner took a job during the reclaim; nothing reclaimed") }
            return "no idle instances to reclaim"
        }
        let rest = busy ? "; a runner took a job, so the rest was left in place" : ""
        return "reclaimed \(removed.count) idle instance(s): \(removed.joined(separator: ", "))\(rest)"
    }
}

/// Why a reclaim could not clear an instance's runner registrations.
private enum RegistrationClearance: Error {
    /// A runner on it is busy; nothing was removed.
    case busy
    /// A removal failed after another succeeded: the instance has lost part of its registrations.
    case partial(any Error)
}
