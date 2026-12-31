import Foundation

extension PartialConfig {
    /// `job_resources:` as written in the file, every key optional.
    struct PartialJobResources: Decodable {
        var enabled: Bool?
        var maxCPUs: Int?
        var maxMemoryGB: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled
            case maxCPUs = "max_cpus"
            case maxMemoryGB = "max_memory_gb"
        }
    }
}

extension ConfigLoader {
    static func parseJobResources(
        _ partial: PartialConfig.PartialJobResources
    ) throws -> KinhinConfig.JobResourcesConfig {
        for (key, value) in [("max_cpus", partial.maxCPUs), ("max_memory_gb", partial.maxMemoryGB)] {
            if let value, value < 1 { throw ConfigError.invalid("job_resources.\(key) must be at least 1") }
        }
        return .init(
            enabled: partial.enabled ?? false, maxCPUs: partial.maxCPUs, maxMemoryGB: partial.maxMemoryGB)
    }

    /// With `job_resources:` on, a label or a `placement:` name that reads as a size would mean two things.
    static func validateJobResources(_ cfg: KinhinConfig) throws {
        guard cfg.jobResources.enabled else { return }
        for name in cfg.placement.sizes.keys.sorted() where JobResources.isSizeLabel("\(Placement.baseName)-\(name)") {
            throw ConfigError.invalid(
                "placement.sizes.\(name): with job_resources on, a size name does not start with cpu or memory")
        }
        let model = RuntimeConfigModel(config: cfg)
        let labels =
            cfg.labels + cfg.accounts.flatMap { $0.labels ?? [] } + model.pools.values.flatMap(\.labels)
            + model.containerPools.entries.flatMap(\.labels) + cfg.effectiveImages().flatMap { $0.labels ?? [] }
        if let label = labels.sorted().first(where: JobResources.isSizeLabel) {
            throw ConfigError.invalid(
                "the label '\(label)' asks for a size: with job_resources on, kinhin adds such labels itself")
        }
    }
}
