import Foundation

/// Gathering the real listings: `probe` and what it asks each runtime.
extension ImageInventory {
    /// The production gatherer: `tart list`, the container/docker listings
    /// (only for runtimes that are installed or configured), and the two
    /// kinhin stores (fleet VMs, derived-image index). `only` restricts both
    /// the probing and the result — a filtered listing never shells out to
    /// the runtimes it was not asked about.
    public static func probe(config: KinhinConfig, only: Set<Runtime>? = nil) async throws -> ImageInventory {
        let fleet = FleetStore().all
        let records = ProjectImageStore().all
        let baked = BakedImageStore().all
        let tart =
            requested(.tart, in: only)
            ? await listTart(config, fleet: fleet)
            : RuntimeImages()  // unused: the section is filtered out below
        return build(
            config: config,
            tart: tart,
            container: requested(.container, in: only) ? try await probeContainer(config) : nil,
            docker: requested(.docker, in: only) ? try await probeDocker(config) : nil,
            fleet: fleet, projectRecords: records, bakedImages: baked, only: only)
    }

    /// Asks one runtime for its local images — the single implementation
    /// behind `image list`, the checklist's image rows and the doctor's
    /// runtime sections, so no surface ships its own copy of "list the
    /// images". Deliberately no health check: the checklist and the doctor
    /// report readiness as their own row and list only when it is green.
    /// Who is running from those images is `withInstances`, used only by
    /// the full inventory. `sizes` adds each image's disk usage (one more
    /// CLI call) for the same reason: the inventory's per-runtime totals,
    /// not the checklist's image-present row.
    public static func listing(
        runtime: Runtime, config: KinhinConfig?, fleet: [VMRecord] = [], sizes: Bool = false
    ) async -> RuntimeImages {
        switch runtime {
        case .tart:
            return await listTart(config, fleet: fleet)
        case .container:
            let container = AppleContainerRuntime()
            let names = await container.localImageNames()
            return RuntimeImages(names: names, sizesGB: sizes ? await container.localImageSizes() : [:])
        case .docker:
            let docker = DockerRuntime(image: config?.docker?.image ?? "kinhin-ci-linux")
            let names = await docker.localImageNames()
            return RuntimeImages(names: names, sizesGB: sizes ? await docker.localImageSizes() : [:])
        }
    }

    /// `images` plus the kinhin instances `list` reports. A failed listing
    /// does not read as "nothing is running": the result carries
    /// `usageUnknown`, which keeps delete and prune away from the runtime's
    /// images. Cancellation propagates.
    static func withInstances(
        _ images: RuntimeImages, runtime: Runtime, list: () async throws -> [String],
        imageUsers: () async throws -> [String: [String]] = { [:] }, keep: [String] = [],
        keepTagPrefixes: [String] = []
    ) async throws -> RuntimeImages {
        var users: [String] = []
        var byImage: [String: [String]] = [:]
        var usageUnknown: String?
        do {
            users = try await list().filter { $0.hasPrefix(InstanceNaming.prefix) }
            // Containers kinhin did not make run from local images too: an image any container uses is in use.
            byImage = try await imageUsers()
        } catch let cancelled as CancellationError {
            throw cancelled
        } catch {
            users = []
            byImage = [:]
            usageUnknown = "could not list \(runtime.rawValue) instances: \(error.localizedDescription)"
        }
        return RuntimeImages(
            unavailable: images.unavailable, names: images.names, sizesGB: images.sizesGB,
            sources: images.sources, instances: users, usageUnknown: usageUnknown, imageUsers: byImage, keep: keep,
            keepTagPrefixes: keepTagPrefixes, storageKeys: images.storageKeys)
    }

    /// `tart list` as a listing: names, sources, sizes — plus the fleet's VM
    /// ids as this runtime's instances (they came from that listing too).
    private static func listTart(_ config: KinhinConfig?, fleet: [VMRecord]) async -> RuntimeImages {
        let tart: TartController
        do {
            tart = try TartController(configuredPath: config?.tartPath)
        } catch {
            // The error names the configured `tart_path:` (or PATH) and the install command.
            return RuntimeImages(unavailable: error.localizedDescription)
        }
        do {
            let entries = try await tart.list()
            return RuntimeImages(
                tartEntries: entries, instances: fleet.map(\.id),
                storageKeys: tartStorageKeys(for: entries.map(\.name)))
        } catch {
            return RuntimeImages(unavailable: "could not list tart images: \(error.localizedDescription)")
        }
    }

    /// The apple-container section, or nil when the runtime is neither
    /// configured nor installed (nothing to say about it).
    private static func probeContainer(_ config: KinhinConfig) async throws -> RuntimeImages? {
        guard config.container != nil || Paths.findExecutable(named: "container") != nil else { return nil }
        if config.container == nil, await AppleContainerRuntime().health() != .ready { return nil }
        switch await AppleContainerRuntime().health() {
        case .ready:
            let images = await listing(runtime: .container, config: config, sizes: true)
            let runtime = AppleContainerRuntime()
            // The init image the installed release boots VMs with, and the firewall init image built on it, are what
            // `isolation: strict` starts from; they are no container's image, so nothing else would keep them.
            let vminit = await runtime.initImageReference()
            return try await withInstances(
                images, runtime: .container,
                list: { try await runtime.existingInstanceIDs() },
                imageUsers: { try await runtime.imageUsers() },
                keep: [vminit, vminit.map { GuestFirewallImages.tag(GuestFirewallImages.initImage, inputs: [$0]) }]
                    .compactMap { $0 },
                // Without the reference the current tag is unknown: keep every tag rather than guess.
                keepTagPrefixes: vminit == nil ? [GuestFirewallImages.initImage + ":"] : [])
        case .missing(_, let fix):
            return RuntimeImages(unavailable: "the container CLI is not installed — \(fix)")
        case .broken(let why):
            return RuntimeImages(unavailable: why)
        }
    }

    /// The Docker section, or nil when the runtime is neither configured nor
    /// installed. Same shape as `probeContainer`.
    private static func probeDocker(_ config: KinhinConfig) async throws -> RuntimeImages? {
        guard config.docker != nil || Paths.findExecutable(named: "docker") != nil else { return nil }
        if config.docker == nil, await DockerRuntime(image: "kinhin-ci-linux").health() != .ready { return nil }
        let docker = DockerRuntime(image: config.docker?.image ?? "kinhin-ci-linux")
        switch await docker.health() {
        case .ready:
            let images = await listing(runtime: .docker, config: config, sizes: true)
            return try await withInstances(
                images, runtime: .docker,
                list: { try await docker.existingInstanceIDs() },
                imageUsers: { try await docker.imageUsers() },
                keep: [GuestFirewallImages.tag(GuestFirewallImages.helperImage)])
        case .missing(_, let fix):
            return RuntimeImages(unavailable: "docker is not available — \(fix)")
        case .broken(let why):
            return RuntimeImages(unavailable: why)
        }
    }
}
