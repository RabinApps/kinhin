import Foundation

// FleetEngine — general `runs-on:` names (`placement:`): the targets this fleet offers and where queued jobs go.
extension FleetEngine {
    /// Rewrites the jobs of each account that ask for a general name to one target with room. Jobs naming their
    /// target claim their room first, so a general job never takes it from them. `accounts` names the account of each
    /// entry of `perAccount`.
    func placeGeneralJobs(
        _ perAccount: [[ForgeJob]], accounts: [String], routerState: Router.Snapshot
    ) async -> (jobs: [[ForgeJob]], notices: Set<String>) {
        let placement = routerState.placement
        guard placement.enabled else { return (perAccount, []) }
        // What the scale plan would leave out, placement leaves out too.
        let unbuilt = await unpreparedContainerPools()
        let listed = routerState.images.isEmpty ? [] : await listedTartVMs()
        let targets = Placement.built(
            routerState.placementTargets(listedDiskGB: cachedTartDiskGB()), unbuiltPools: unbuilt,
            listedImages: Set(listed.map(\.name)))
        let general = Placement.allNames(sizes: placement.sizes)
        // The caps and pool shapes exactly as the scale plan sees them.
        var room = PlacementRoom(
            input: scalePlanInput(demand: Demand(), attached: [], unpreparedContainerPools: unbuilt))
        for (account, job) in zip(accounts, perAccount).flatMap({ account, jobs in jobs.map { (account, $0) } })
        where !job.isAssigned && Set((job.labels ?? []).map { $0.lowercased() }).isDisjoint(with: general) {
            let runtime = routerState.model.runtime(for: job)
            let image = runtime == .tart ? ImageRouting.image(for: job.labels, in: routerState.images)?.name : nil
            let pool = runtime == .appleContainer ? routerState.model.containerPools.pool(for: job.labels)?.name : nil
            let key = PlacementRoom.Key(
                runtime: runtime, image: image == routerState.baseImage ? nil : image, pool: pool)
            if let size = job.resources?.asked, room.claimStarted(key, size: size, account: account) { continue }
            _ = room.claim(key, size: job.resources?.asked)
        }
        var notices: Set<String> = []
        let placed = zip(accounts, perAccount).map { account, jobs in
            // An account whose runners stay outside the guest is served on macOS Tart VMs alone.
            let usable =
                config.needsOutsideRunner(account: account)
                ? targets.filter {
                    strictRefusal(runtime: $0.runtime, pool: $0.pool, image: $0.image, account: account) == nil
                } : targets
            // A job that asks for its own CPUs and memory goes to a target that can ever give it them.
            func canServe(_ target: Placement.Target, _ job: ForgeJob) -> Bool {
                guard let request = job.resources, let sizing = routerState.sizing else { return true }
                let landed = JobSizing.Target(
                    runtime: target.runtime, configured: .init(cpu: target.cpus, memoryGB: target.memoryGB),
                    isMacOS: target.os == .macOS)
                if case .size = sizing.outcome(of: request, on: landed) { return true }
                return false
            }
            func key(_ target: Placement.Target) -> PlacementRoom.Key {
                .init(runtime: target.runtime, image: target.image, pool: target.pool)
            }
            let result = Placement.resolve(
                jobs, targets: usable, sizes: placement.sizes, canServe: canServe,
                isStarted: { target, job in
                    job.resources?.asked.map { room.claimStarted(key(target), size: $0, account: account) } ?? false
                },
                claim: { target, job in job.isAssigned || room.claim(key(target), size: job.resources?.asked) })
            for job in result.unplaceable {
                let asked = (job.labels ?? []).joined(separator: ", ")
                notices.insert(
                    "no target can serve [\(asked)]: check placement.sizes, the pools' sizes "
                        + "and that their images are prepared")
            }
            return result.jobs
        }
        return (placed, notices)
    }

    /// Disk sizes from the last `tart list`, without asking for a new one.
    func cachedTartDiskGB() -> [String: Int] {
        tartListing.withLock { state in
            Dictionary(
                state.vms.compactMap { vm in vm.diskGB.map { (vm.name, $0) } }, uniquingKeysWith: { first, _ in first })
        }
    }
}
