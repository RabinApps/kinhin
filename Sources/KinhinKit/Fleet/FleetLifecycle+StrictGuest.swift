import Foundation

// FleetEngine — runners that share a `strict` Tart guest (`runners_per_vm` above 1).
//
// Each runner takes one job and is its own guest user. While siblings are still at work, a runner whose job is over has
// its user removed with everything it left behind, so the guest never holds a finished job's processes, listeners or
// files beside a running one. A user is never reused. If that cannot be done, the guest is deleted: a `strict` guest
// does not keep a process of a job that is over next to one that is running.
extension FleetEngine {
    /// Whether `id` is a `strict` Tart instance that hosts several runners.
    func sharesStrictGuest(_ id: String) -> Bool {
        guard let record = store.all.first(where: { $0.id == id }) else { return false }
        return record.runtimeID == .tart && Self.builtMode(record) == .strict && (record.runners ?? 1) > 1
    }

    /// Slots of `expected` whose runner was listed at least once (it registered, even if no poll caught it online) and
    /// is no longer listed, so it finished or was retired: judged on the list the watch read, to be confirmed on a fresh
    /// one before anything is removed.
    static func finishedRunnerCandidates(
        expected: [String], wasListed: Set<String>, reaped: Set<String>, listed: [ForgeRunner]
    ) -> [String] {
        let present = Set(listed.map(\.name))
        return expected.filter { wasListed.contains($0) && !reaped.contains($0) && !present.contains($0) }
    }

    /// Removes the user of `runner` (a name from `runnerNames`) in `id`'s guest. False when the guest could not be
    /// asked, or did not end with the user, its group, its processes and its files gone. Cancellation is rethrown so a
    /// stopped watch cannot count it as a failed removal and delete the guest.
    func reapRunnerUser(id: String, runner: String, in allRunners: [String]) async throws -> Bool {
        guard let slot = allRunners.firstIndex(of: runner),
            let record = store.all.first(where: { $0.id == id })
        else { return false }
        do {
            let result = try await runtime(for: record).execRegistration(
                id, ip: record.ip, RunnerBootstrap.reapRunnerUserScript(index: slot + 1), timeout: 120)
            if !result.succeeded {
                Log.warn(id, "could not remove the user of \(runner): exit \(result.exitCode) \(result.failureExcerpt)")
            }
            return result.succeeded
        } catch {
            if error is CancellationError { throw error }
            Log.warn(id, "could not remove the user of \(runner): \(error.localizedDescription)")
            return false
        }
    }
}
