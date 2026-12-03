import Foundation

// FleetEngine — general `runs-on:` names (`placement:`): the targets this fleet offers and where queued jobs go.
extension FleetEngine {
    /// Rewrites the jobs of each account that ask for a general name to one target with room. Jobs naming their
    /// target claim their room first, so a general job never takes it from them.
    func placeGeneralJobs(
        _ perAccount: [[ForgeJob]], routerState: Router.Snapshot
    ) -> (jobs: [[ForgeJob]], notices: Set<String>) {
        let placement = routerState.placement
        guard placement.enabled else { return (perAccount, []) }
        let targets = routerState.placementTargets
        let general = Placement.allNames(sizes: placement.sizes)
        // The caps and pool shapes exactly as the scale plan sees them.
        var room = PlacementRoom(input: scalePlanInput(demand: Demand(), attached: []))
        for job in perAccount.joined()
        where !job.isAssigned && Set((job.labels ?? []).map { $0.lowercased() }).isDisjoint(with: general) {
            let runtime = routerState.model.runtime(for: job)
            let image = runtime == .tart ? ImageRouting.image(for: job.labels, in: routerState.images)?.name : nil
            let pool = runtime == .appleContainer ? routerState.model.containerPools.pool(for: job.labels)?.name : nil
            _ = room.claim(
                .init(runtime: runtime, image: image == routerState.baseImage ? nil : image, pool: pool))
        }
        var notices: Set<String> = []
        let placed = perAccount.map { jobs in
            let result = Placement.resolve(jobs, targets: targets, sizes: placement.sizes) { target, job in
                job.isAssigned || room.claim(.init(runtime: target.runtime, image: target.image, pool: target.pool))
            }
            for job in result.unplaceable {
                let asked = (job.labels ?? []).joined(separator: ", ")
                notices.insert("no target can serve [\(asked)]: check placement.sizes and the pools' sizes")
            }
            return result.jobs
        }
        return (placed, notices)
    }
}
