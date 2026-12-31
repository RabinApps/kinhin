import Foundation

// FleetEngine — jobs that ask for their own CPUs and memory (`job_resources:`): read when the queue is, checked against
// the target they land on, and handed to the scale plan apart from the ordinary demand (`ScalePlan.SizedJob`).
extension FleetEngine {
    /// The sized jobs of one pass.
    struct SizedDemand {
        var jobs: [ScalePlan.SizedJob] = []
        /// Why a job's request can never be met, by `ForgeJob.queueKey`.
        var refusals: [String: String] = [:]
        var notices: Set<String> = []
    }

    /// `jobs` with their size labels read, while `job_resources:` is on.
    static func readingResources(_ jobs: [ForgeJob], routerState: Router.Snapshot) -> [ForgeJob] {
        routerState.sizing == nil ? jobs : jobs.map { $0.readingResources() }
    }

    /// The image each Tart job of `forge` runs on, with only the ordinary jobs counted per image: a sized job is
    /// planned by itself.
    func projectImages(
        of jobs: [ForgeJob], forge: Forge, routerState: Router.Snapshot, pinned: Set<String>
    ) async -> ProjectImageDemand {
        var result = await resolveProjectImages(
            for: Self.countedJobs(jobs, account: forge.account, routerState: routerState, pinned: pinned),
            forge: forge, routerState: routerState)
        let sized = jobs.filter { $0.resources != nil }
        guard !sized.isEmpty else { return result }
        let theirs = await resolveProjectImages(for: sized, forge: forge, routerState: routerState)
        result.imageOfJob.merge(theirs.imageOfJob) { first, _ in first }
        result.notices.formUnion(theirs.notices)
        return result
    }

    /// Checks every sized job of the queue against the target it is routed to. `refused` accounts get no runner.
    func sizedDemand(
        _ queue: [(account: String, jobs: [ForgeJob])], refused: Set<String>, routerState: Router.Snapshot,
        imageOfJob: [String: String]
    ) -> SizedDemand {
        var result = SizedDemand()
        guard let sizing = routerState.sizing else { return result }
        let pins = queuePins.withLock { $0 }
        for (account, jobs) in queue where !refused.contains(account) {
            for job in jobs {
                guard let request = job.resources else { continue }
                let key = job.queueKey(account: account)
                let runtime = routerState.model.runtime(for: job)
                let image = runtime == .tart ? imageOfJob[key].flatMap { $0.isEmpty ? nil : $0 } : nil
                let pool = runtime == .appleContainer ? routerState.model.containerPools.pool(for: job.labels) : nil
                let target = sizingTarget(runtime: runtime, image: image, pool: pool?.name)
                switch sizing.outcome(of: request, on: target) {
                case .refused(let reason):
                    result.refusals[key] = reason
                    result.notices.insert("\(job.name) cannot run: \(reason)")
                case .size(let size):
                    guard let asked = request.asked else { continue }
                    result.jobs.append(
                        .init(
                            account: account, runtime: runtime, image: image, pool: pool?.name, request: asked,
                            size: size, enqueuedAt: job.correlation?.enqueuedAt, pin: pins.firstIndex(of: key)))
                }
            }
        }
        reportRefusals(result.notices)
        return result
    }

    /// Logs each refusal once, for as long as its job waits.
    private func reportRefusals(_ notices: Set<String>) {
        let fresh = loggedSizeRefusals.withLock { logged -> Set<String> in
            let fresh = notices.subtracting(logged)
            logged = notices
            return fresh
        }
        for notice in fresh.sorted() { Log.warn("engine", "job_resources: \(notice)") }
    }

    private func sizingTarget(runtime: RuntimeID, image: String?, pool: String?) -> JobSizing.Target {
        var record = VMRecord(id: "")
        record.runtimeID = runtime
        record.pool = pool
        record.stampShape(from: config)
        return .init(
            runtime: runtime, configured: .init(cpu: record.cpus ?? 0, memoryGB: record.memoryGB ?? 0),
            isMacOS: runtime == .tart && isMacOSImage(image))
    }

    /// Whether the Tart image (nil = the base one) is a macOS one: what Tart said, else what the config bakes it from.
    /// A per-project image has the base image's system.
    private func isMacOSImage(_ image: String?) -> Bool {
        if let known = guestKinds.withLock({ $0[image ?? ""] }) { return known }
        let named = image.flatMap { name in config.images.first { $0.name == name } }
        let base = named == nil ? config.baseImage : named?.baseImage
        return base.map(TartBaseImage.isLinux) != true
    }

    /// Adds what the scale plan needs to know of the sized jobs. One that no runner may be started for (`strict`
    /// refuses the pair, or its pool is not built) is left out, so it holds no room.
    func addSizedJobs(_ jobs: [ScalePlan.SizedJob], to input: inout ScalePlan.Input) {
        guard let sizing = router.snapshot.sizing else { return }
        input.jobBudgets = sizing.budgets
        input.jobShares = sizing.shares
        input.dockerMaxSlots = config.activeDocker?.maxSlots
        input.sizedJobs = jobs.filter {
            strictRefusal(runtime: $0.runtime, pool: $0.pool, image: $0.image, account: $0.account) == nil
        }
    }
}
