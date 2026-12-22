import Foundation

// FleetEngine — the forge check every scale-down passes before it deletes.
extension FleetEngine {
    /// Why an idle instance is deleted: `jobs finished` when the forge reports a finished job on its runner, else
    /// `scale down`. A short job can finish between two polls, so the exit watch never saw it busy; a delete as a
    /// scale-down would then skip the job's completion and verdict. A VM's runner names are unique to it (the VM id
    /// carries a timestamp and a suffix), so a finished job found under them is this instance's own.
    func scaleDownReason(for id: String) async -> String {
        guard let record = store.all.first(where: { $0.id == id }),
            let forge = forgeState.withLock({ $0.byPlatform[record.platform ?? ForgeID.github.rawValue] })
        else { return "scale down" }
        // The job's state flips to completed a moment after its runner goes idle, so the read is retried briefly.
        for attempt in 0..<4 {
            if Task.isCancelled { break }
            // An unreadable verdict only names the delete "scale down".
            if let outcome = try? await forge.jobOutcome(forVM: id),
                outcome.result != nil || outcome.completedAt != nil
            {
                return "jobs finished"
            }
            // A cancelled sleep: the loop's own check ends it.
            if attempt < 3 { try? await Task.sleep(for: .seconds(1)) }
        }
        return "scale down"
    }

    /// Whether a planned scale-down of `id` may go ahead.
    ///
    /// The plan reads record phases, which the exit watch sets from a cached runner list (seconds old). A runner
    /// that picked a job up since then still reads `.ready`, and on a forge whose queue lists only waiting jobs
    /// (Gitea 1.25+, GitLab, GitHub) that same pickup is what empties the queue and makes the instance look surplus.
    /// Without this check the pass right after a pickup deleted the runner mid-job (found by the e2e suite on Gitea
    /// 1.26 with `min_runners: 0`). So, like the exit watch, a delete is confirmed against the forge: a busy runner
    /// re-phases its record and is kept, and an unreadable list keeps it too.
    func confirmIdleForScaleDown(_ id: String) async -> Bool {
        guard let record = store.all.first(where: { $0.id == id }), record.phase == .ready else { return false }
        // A detached forge: nothing can be running on its behalf. An adopted record has no account yet and is read
        // against the default one, as its lifecycle is.
        let account = record.platform ?? ForgeID.github.rawValue
        guard let forge = forgeState.withLock({ $0.byPlatform[account] }) else {
            return true
        }
        let expected = Self.runnerNames(for: id, count: runnerCount(of: id))
        do {
            let runners = try await observedRunners(of: forge, expected: expected, fresh: true)
            guard !runners.contains(where: \.busy) else {
                Log.info(id, "keeping: its runner took a job since the pass began")
                updateRecord(id) { $0.phase = .busy }
                return false
            }
            return true
        } catch {
            Log.warn(id, "holding scale-down: \(forge.name) runner list failed (\(error.localizedDescription))")
            return false
        }
    }

    /// `confirmIdleForScaleDown`, for a caller that deletes the instance next: where the forge refuses to remove a
    /// runner that has a job, its runners are removed first, so none can be given one before the teardown. A refusal
    /// keeps the instance, and so does any other failure; a later pass tries again.
    func closeIdleForScaleDown(_ id: String) async -> Bool {
        guard await confirmIdleForScaleDown(id) else { return false }
        let account = store.all.first { $0.id == id }?.platform ?? ForgeID.github.rawValue
        guard let forge = forgeState.withLock({ $0.byPlatform[account] }), forge.refusesToRemoveBusyRunners else {
            return true
        }
        do {
            let names = Self.runnerNames(for: id, count: runnerCount(of: id))
            for runner in try await observedRunners(of: forge, expected: names, fresh: true) {
                try await forge.deleteRunner(id: runner.id)
            }
            return true
        } catch {
            Log.info(id, "keeping: \(forge.name) did not remove its runner (\(error.localizedDescription))")
            return false
        }
    }

    /// Puts `.busy` records that nothing watches back in the pool once their runners are idle.
    ///
    /// The scale-down check above and the idle reclaim set `.busy` on a runner they found working. An ephemeral or
    /// scale-set runner's exit watch moves it back, but a classic persistent runner has no watch after registration,
    /// and a warm instance has no lifecycle at all, so without this the record stayed `.busy` for good: the fleet never
    /// read as idle again and the reclaim deferred forever. Each pass reads the shared (seconds-old) runner list: no
    /// busy runner returns the record to `.ready` (`.warm` for an unclaimed warm instance). A stale "idle" costs
    /// nothing, since scale-down and the reclaim both re-confirm against the forge before they delete; a failed read
    /// leaves the record as it is.
    func recoverIdleBusyRecords() async {
        for record in store.all where record.phase == .busy && record.job == nil && record.runningJobs == nil {
            let restored: VMPhase = record.pooled == true ? .warm : .ready
            let forges: [Forge]
            if restored == .warm {
                forges = forgeState.withLock { Array($0.byPlatform.values) }
            } else {
                let account = record.platform ?? ForgeID.github.rawValue
                // A watched runner's exit watch owns its phase; a detached forge is the adoption path's to settle.
                guard let forge = forgeState.withLock({ $0.byPlatform[account] }),
                    !watchesRunnerExit(of: record.id, on: forge)
                else {
                    continue
                }
                forges = [forge]
            }
            let expected = Self.runnerNames(for: record.id, count: runnerCount(of: record.id))
            var busy = false
            do {
                for forge in forges where !busy {
                    busy = try await observedRunners(of: forge, expected: expected, fresh: false).contains(
                        where: \.busy)
                }
            } catch {
                continue
            }
            guard !busy else { continue }
            var recovered = false
            updateRecord(record.id) { current in
                guard current.phase == .busy else { return }
                current.phase = restored
                recovered = true
            }
            if recovered { Log.info(record.id, "its runner is idle again; back to \(restored.rawValue)") }
        }
    }
}
