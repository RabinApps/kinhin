import Foundation

// MARK: - Linux container sections (container:, docker:)

extension ConfigLoader {
    static func parseContainer(_ container: PartialConfig.PartialContainer) throws -> KinhinConfig.ContainerConfig {
        // With `pools:`, the section's own image is only the default for pools that leave theirs out.
        if container.pools != nil, container.image == nil { return try parseContainerPools(container) }
        guard let containerImage = container.image, !containerImage.isEmpty else {
            throw ConfigError.invalid(
                "container.image must not be empty (a Linux OCI image baked with runner agents)")
        }
        try Self.requireSafeImageReference(containerImage, key: "container.image")
        if let cpus = container.cpus, cpus < 1 {
            throw ConfigError.invalid("container.cpus must be >= 1")
        }
        if let mem = container.memoryGB, mem < 2 {
            throw ConfigError.invalid("container.memory_gb must be >= 2")
        }
        let platform = try Self.parsedContainerPlatform(container.platform, key: "container.platform") ?? .native
        if let minIdle = container.minIdle, minIdle < 0 {
            throw ConfigError.invalid("container.min_idle must be >= 0")
        }
        if let ttl = container.registryCacheTTLHours, !Self.registryCacheTTLRange.contains(ttl) {
            throw ConfigError.invalid(
                "container.registry_cache_ttl_hours must be between \(Self.registryCacheTTLRange.lowerBound) (cached "
                    + "layers never expire) and \(Self.registryCacheTTLRange.upperBound), got \(ttl)")
        }
        let containerBase = try Self.validatedBaseImage(container.baseImage, key: "container.base_image")
        let flags = try Self.validatedContainerRunFlags(container.flags, key: "container.flags")
        let toolchains = try Self.parseTargetToolchains(
            container.toolchains, key: "container.toolchains", platform: .linux)
        try Self.validateToolLabels(
            container.labels, derived: toolchains?.runnerLabels(platform: .linux) ?? [], key: "container.labels")
        // The section's labels stay as written, here and in every pool that inherits them: the release's labels are
        // derived where runners register (`ContainerConfig.advertisedLabels`, `Pool.advertisedLabels`).
        let section = KinhinConfig.ContainerConfig(
            image: containerImage,
            cpus: container.cpus ?? KinhinConfig.ContainerConfig.defaultCPUs,
            memoryGB: container.memoryGB ?? KinhinConfig.ContainerConfig.defaultMemoryGB,
            labels: container.labels,
            baseImage: containerBase,
            fleetLabels: container.fleetLabels,
            minIdle: container.minIdle ?? 0,
            docker: container.docker?.enabled ?? false,
            dockerCache: container.docker?.cache ?? true,
            dockerBuildCache: container.docker?.buildCache ?? false,
            flags: flags,
            platform: platform,
            enabled: container.enabled ?? true,
            registryCacheTTLHours: container.registryCacheTTLHours,
            provisionScript: try Self.validatedProvisionScript(
                container.provisionScript, key: "container.provision_script"),
            toolchains: toolchains,
            dockerBuildCacheGB: try Self.validatedBuildCacheGB(
                container.docker?.buildCacheGB, key: "container.docker.build_cache_gb"),
            diskGB: try Self.validatedContainerDiskGB(container.diskGB, key: "container.disk_gb"))
        guard container.pools != nil else { return section }
        return try parseContainerPools(container, section: section)
    }

    /// What `container.registry_cache_ttl_hours` accepts: 0 (never expire) up to ten years.
    static let registryCacheTTLRange = 0...87_600

    /// `raw` (the value at `key`) as a platform; nil when unset.
    static func parsedContainerPlatform(_ raw: String?, key: String) throws -> LinuxPlatform? {
        guard let raw else { return nil }
        guard let parsed = LinuxPlatform(configValue: raw) else {
            throw ConfigError.invalid("\(key) must be linux/arm64 or linux/amd64, got \"\(raw)\"")
        }
        return parsed
    }

    static func parseDocker(_ docker: PartialConfig.PartialDocker) throws -> KinhinConfig.DockerForgeConfig {
        guard let dockerImage = docker.image, !dockerImage.isEmpty else {
            throw ConfigError.invalid("docker.image must not be empty (a Linux OCI image baked with runner agents)")
        }
        try Self.requireSafeImageReference(dockerImage, key: "docker.image")
        if let cpus = docker.cpus, cpus < 1 {
            throw ConfigError.invalid("docker.cpus must be >= 1")
        }
        if let mem = docker.memoryGB, mem < 1 {
            throw ConfigError.invalid("docker.memory_gb must be >= 1")
        }
        if let slots = docker.maxSlots, slots < 1 {
            throw ConfigError.invalid("docker.max_slots must be >= 1")
        }
        let maxSlots = docker.maxSlots ?? KinhinConfig.DockerForgeConfig.defaultMaxSlots
        if let minIdle = docker.minIdle {
            guard minIdle >= 0 else { throw ConfigError.invalid("docker.min_idle must be >= 0") }
            if let message = MinIdleValidation.dockerSlotsMessage(minIdle: minIdle, maxSlots: maxSlots) {
                throw ConfigError.invalid(message)
            }
        }
        let dockerBase = try Self.validatedBaseImage(docker.baseImage, key: "docker.base_image")
        var dockerPlatform = LinuxPlatform.native
        if let raw = docker.platform {
            guard let parsed = LinuxPlatform(configValue: raw) else {
                throw ConfigError.invalid("docker.platform must be linux/arm64 or linux/amd64, got \"\(raw)\"")
            }
            dockerPlatform = parsed
        }
        return KinhinConfig.DockerForgeConfig(
            image: dockerImage,
            cpus: docker.cpus ?? KinhinConfig.DockerForgeConfig.defaultCPUs,
            memoryGB: docker.memoryGB ?? KinhinConfig.DockerForgeConfig.defaultMemoryGB,
            maxSlots: maxSlots,
            baseImage: dockerBase,
            platform: dockerPlatform,
            fleetLabels: docker.fleetLabels,
            minIdle: docker.minIdle ?? 0,
            enabled: docker.enabled ?? true,
            provisionScript: try Self.validatedProvisionScript(docker.provisionScript, key: "docker.provision_script"),
            toolchains: try Self.parseTargetToolchains(docker.toolchains, key: "docker.toolchains", platform: .linux),
            runtimeSandbox: try parseRuntimeSandbox(docker.runtimeSandbox, key: "docker.runtime_sandbox"),
            diskGB: try Self.validatedContainerDiskGB(docker.diskGB, key: "docker.disk_gb")
        )
    }

    /// A `provision_script` value: nil when unset, an error when blank (the key is there to name a script).
    static func validatedProvisionScript(_ raw: String?, key: String) throws -> String? {
        guard let raw else { return nil }
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ConfigError.invalid("\(key) must not be empty (remove the key or point it at a script file)")
        }
        return raw
    }

    /// An OCI image reference is passed to `docker run` / `container run` as a
    /// positional argument: a leading dash would be read as a flag, and whitespace
    /// or control characters never belong in a reference.
    static func requireSafeImageReference(_ image: String, key: String) throws {
        let safe = image.range(of: #"^[A-Za-z0-9][A-Za-z0-9._/:@+-]*\z"#, options: .regularExpression) != nil
        guard safe else {
            throw ConfigError.invalid(
                "\(key) '\(image)' is not a valid image reference (letters, digits and . _ / : @ + -; no leading dash)")
        }
    }
}
