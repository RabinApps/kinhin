import Foundation

extension Router.Snapshot {
    /// The labels a runner of this runtime, Tart image and container pool registers with, before general names.
    func targetLabels(runtime: RuntimeID, image: String?, pool: String?) -> [String]? {
        // A named container pool's runners carry that pool's labels (its own and `kinhin-container-<name>`).
        if runtime == .appleContainer, let entry = model.containerPools.entry(named: pool) { return entry.labels }
        let labels = model.pools[runtime]?.labels
        // A tart instance cloned from a named image also advertises that image's labels, so the jobs that ask for
        // them (`runs-on: [..., xcode]`) can land on it. The default image's `image_labels:` (and its Linux-base
        // macOS strip) ride the synthesized default entry — an unlabeled clone resolves to `image:`'s name.
        guard runtime == .tart, let labels, let entry = images.first(where: { $0.name == (image ?? baseImage) })
        else { return labels }
        var base = labels
        var extra = entry.labels ?? []
        // A Linux Tart VM must not advertise macOS-only fleet labels — otherwise it would attract macOS jobs it
        // cannot run. Only a curated Linux base can be reliably identified; custom names keep the fleet labels. The
        // image's own labels are user config: they must not reintroduce what the Linux base took off.
        if TartBaseImage.isLinux(entry.baseImage) {
            base = base.filter { $0.lowercased() != "macos" }
            extra = extra.filter { $0.lowercased() != "macos" }
        }
        return base + extra.filter { label in !base.contains { $0.caseInsensitiveCompare(label) == .orderedSame } }
    }

    /// `targetLabels` plus the general names the target serves.
    func registeredLabels(runtime: RuntimeID, image: String?, pool: String?) -> [String]? {
        guard let labels = targetLabels(runtime: runtime, image: image, pool: pool) else { return nil }
        let name = image == baseImage ? nil : image
        let entry = pool.flatMap { model.containerPools.entry(named: $0) }?.name
        // A derived per-project image is the base image with more baked, so it serves what the base serves.
        let known = placementTargets.contains { $0.runtime == runtime && $0.image == name }
        let wanted = known ? name : nil
        guard
            let target = placementTargets.first(where: {
                $0.runtime == runtime && $0.image == wanted && $0.pool == entry
            })
        else { return labels }
        let general = target.names(sizes: placement.sizes)
        return labels + general.filter { name in !labels.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
    }

    /// Every target general names may use. Host is never one.
    static func placementTargets(for config: KinhinConfig, snapshot: Router.Snapshot) -> [Placement.Target] {
        guard config.placement.enabled else { return [] }
        let excluded = Set(config.placement.exclude)
        let pools = snapshot.model.pools
        var targets: [Placement.Target] = []
        func labels(_ runtime: RuntimeID, image: String? = nil, pool: String? = nil) -> [String] {
            snapshot.targetLabels(runtime: runtime, image: image, pool: pool) ?? []
        }
        if pools[.tart] != nil, !excluded.contains("tart") {
            // The base image first (no name), then the named ones.
            let named = snapshot.images.filter { $0.name != config.image }
            for image in [nil] + named.map({ Optional($0.name) }) where !excluded.contains(image ?? config.image) {
                let base = image.flatMap { name in named.first { $0.name == name }?.baseImage } ?? config.baseImage
                let linux = base.map(TartBaseImage.isLinux) == true
                // A named image on a Linux base keeps the base's OS; one with no base of its own is macOS.
                let isLinux = image == nil ? config.baseImage.map(TartBaseImage.isLinux) == true : linux
                targets.append(
                    .init(
                        runtime: .tart, image: image, os: isLinux ? .linux : .macOS, cpus: config.vm.cpuCount,
                        memoryGB: config.vm.memoryGB, diskGB: config.diskGB,
                        routingLabels: labels(.tart, image: image)))
            }
        }
        if pools[.appleContainer] != nil, !excluded.contains("container"), let container = config.activeContainer {
            for pool in container.enabledPools where !excluded.contains(pool.name) {
                let name = pool.isNamed ? pool.name : nil
                targets.append(
                    .init(
                        runtime: .appleContainer, pool: name, os: .linux, cpus: pool.cpus, memoryGB: pool.memoryGB,
                        routingLabels: labels(.appleContainer, pool: name)))
            }
        }
        if pools[.docker] != nil, !excluded.contains("docker"), let docker = config.activeDocker {
            targets.append(
                .init(
                    runtime: .docker, os: .linux, cpus: docker.cpus, memoryGB: docker.memoryGB,
                    routingLabels: labels(.docker)))
        }
        return targets
    }
}
