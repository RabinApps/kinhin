import Foundation

// FleetEngine — per-project toolchain images: resolving each queued job's
// toolchains, binding new VMs to the derived image their demand needs, and
// building the route a record provisions from.
extension FleetEngine {
    /// What `resolveProjectImages` learned about one forge's queue.
    struct ProjectImageDemand {
        /// Queued tart jobs per image name: a named `images:` entry, or a ready derived project image.
        var byImage: [String: Int] = [:]
        /// The image of each job counted in `byImage`, by `ForgeJob.queueKey`.
        var imageOfJob: [String: String] = [:]
        /// Notices for jobs still waiting on a bake, deduplicated.
        var notices: Set<String> = []
    }

    /// Resolves every queued tart job of `forge` to its toolchain set and the
    /// derived image that serves it. Jobs whose image is still baking (or
    /// failed) count as base-image demand, so they run on the base image
    /// meanwhile and never wait on a bake.
    func resolveProjectImages(
        for jobs: [ForgeJob], forge: Forge, routerState: Router.Snapshot
    ) async -> ProjectImageDemand {
        var result = ProjectImageDemand()
        let projects = routerState.projects
        let images = routerState.images
        guard !projects.isEmpty || !images.isEmpty else { return result }
        let model = routerState.model
        // Jobs on a named image are counted straight away; the rest need their
        // repository's toolchains resolved. Those lookups (repo file reads)
        // run concurrently, bounded, then the results are applied in job
        // order so the bake requests and notices stay deterministic.
        var candidates: [ForgeJob] = []
        for job in jobs where model.runtime(for: job) == .tart {
            // A job that requests a named image's labels runs on that image; per-project
            // toolchain images are derived from the main image only, so they do not apply.
            if let named = ImageRouting.image(for: job.labels, in: images) {
                // The default `image:`'s synthesized entry (from `image_labels:` or a
                // Linux base) counts as base-image demand: ScalePlan keys those records
                // as the empty string, so demand and supply meet under one key.
                let key = named.name == routerState.baseImage ? "" : named.name
                result.byImage[key, default: 0] += 1
                result.imageOfJob[job.queueKey(account: forge.account)] = key
                continue
            }
            if !projects.isEmpty { candidates.append(job) }
        }
        let source = projectSource
        // Only cancellation can fail the lookups; the guard below stops like the pass.
        let resolutions = try? await boundedMap(candidates, limit: 4) { job in
            await source.resolve(job: job, forge: forge, projects: projects)
        }
        guard let resolutions else { return result }  // cancelled mid-lookup
        for (job, resolution) in zip(candidates, resolutions) {
            if let warning = resolution.warning { Log.warn("engine", warning) }
            guard let toolchains = resolution.toolchains else { continue }
            guard
                // request throws only CancellationError: stop like a cancelled lookup above.
                let availability = try? await projectImages.request(
                    toolchains: toolchains, cacheRepository: resolution.cacheRepository)
            else { return result }
            switch availability {
            case .ready(let name):
                result.byImage[name, default: 0] += 1
                result.imageOfJob[job.queueKey(account: forge.account)] = name
            case .building:
                let repo = job.repository ?? "a repository"
                result.notices.insert(
                    "baking image for \(repo) (\(ProjectImageBuilder.summary(of: toolchains))), using base meanwhile")
            case .failed(_, let reason):
                let repo = job.repository ?? "a repository"
                result.notices.insert("image for \(repo) failed to bake (\(reason)); using the base image")
            }
        }
        return result
    }

    /// The route a record provisions and registers with: the fleet's base
    /// image, or the derived image it was bound to at spawn.
    func route(forRecord id: String) -> RepoRoute {
        var route = baseRoute(forRecord: id)
        route.relay = relayPlans.withLock { $0[id] }
        return route
    }

    private func baseRoute(forRecord id: String) -> RepoRoute {
        guard let stored = store.all.first(where: { $0.id == id }) else { return RepoRoute.from(config: config) }
        let isolation = Self.policy(of: stored)
        let ephemeral = isEphemeral(id)
        let outside = stored.outsideRunner == true
        guard let image = stored.image, let record = projectStore.record(named: image) else {
            return RepoRoute.from(
                config: config, image: stored.image, isolation: isolation, ephemeral: ephemeral, outsideRunner: outside)
        }
        let cacheScope = record.cacheScope(for: isolation.cache)
        return RepoRoute.from(
            config: config, image: image, toolchains: record.toolchains.config, cacheMount: cacheScope != nil,
            cacheScope: cacheScope, isolation: isolation, ephemeral: ephemeral, outsideRunner: outside)
    }

    /// Daily sweep of derived images beyond `max_project_images` / the age
    /// limit. Images a live instance was cloned from are kept.
    func pruneProjectImages() async {
        let inUse = Set(store.all.compactMap(\.image))
        await projectImages.prune(
            maxImages: config.maxProjectImages ?? ProjectImageBuilder.defaultMaxImages,
            maxAgeDays: ToolchainCachePolicy(from: config.toolchainCache).maxAgeDays, inUse: inUse)
    }
}
