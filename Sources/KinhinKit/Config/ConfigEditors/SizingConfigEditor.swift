import Foundation

/// Changes the CPUs and memory of a runtime's instances, for the app and `kinhin runtimes size`. The file is written
/// once, in place (named container pools rewrite the `container:` section), and only when it still loads.
public enum SizingConfigEditor {
    public struct Change: Equatable, Sendable {
        public var cpus: Int?
        public var memoryGB: Int?
        public init(cpus: Int? = nil, memoryGB: Int? = nil) {
            self.cpus = cpus
            self.memoryGB = memoryGB
        }
    }

    /// Sets the size of `runtime`'s instances, or of the named Apple container pool `pool`.
    @discardableResult
    public static func apply(
        _ change: Change, runtime: RuntimeID, pool: String? = nil, to url: URL = Paths.config,
        host: HostFacts = .current()
    )
        throws -> String
    {
        guard change.cpus != nil || change.memoryGB != nil else {
            throw ConfigEditError.validation("give the CPUs, the memory, or both")
        }
        if let cpus = change.cpus, cpus < 1 { throw ConfigEditError.validation("CPUs must be at least 1") }
        if let memory = change.memoryGB, memory < (runtime == .docker ? 1 : 2) {
            throw ConfigEditError.validation("memory must be at least \(runtime == .docker ? 1 : 2) GB")
        }
        if let pool {
            guard runtime == .appleContainer else {
                throw ConfigEditError.unsupported("only Apple container has named pools")
            }
            return try applyPool(change, named: pool, to: url, host: host)
        }
        // Pools with their own size ignore the top-level one, so a change there would look saved and do nothing.
        if runtime == .appleContainer, let pools = try ConfigStore.snapshot(at: url)?.container?.pools,
            !pools.isEmpty
        {
            let names = pools.map(\.name).joined(separator: ", ")
            throw ConfigEditError.unsupported("Apple container has named pools (\(names)); choose one with --pool")
        }
        let fields: [GeneralConfigEditor.Field]
        switch runtime {
        case .tart:
            fields = [change.cpus.map { .vmCPU($0) }, change.memoryGB.map { .vmMemoryGB($0) }].compactMap { $0 }
        case .appleContainer:
            fields = [change.cpus.map { .containerCPUs($0) }, change.memoryGB.map { .containerMemoryGB($0) }]
                .compactMap { $0 }
        case .docker:
            fields = [change.cpus.map { .dockerCPUs($0) }, change.memoryGB.map { .dockerMemoryGB($0) }]
                .compactMap { $0 }
        default:
            throw ConfigEditError.unsupported("host jobs run on this Mac itself and have no size")
        }
        return try ConfigFileEdit.apply(to: url, host: host) { yaml in
            try fields.reduce(yaml) { try GeneralConfigEditor.replace(field: $1, in: $0) }
        }
    }

    private static func applyPool(_ change: Change, named name: String, to url: URL, host: HostFacts) throws -> String {
        guard let container = try ConfigStore.snapshot(at: url)?.container,
            var pool = container.pools.first(where: { $0.name == name })
        else { throw ConfigEditError.unsupported("no container pool named '\(name)' in config.yaml") }
        if let cpus = change.cpus { pool.cpus = cpus }
        if let memory = change.memoryGB { pool.memoryGB = memory }
        return try ContainerPoolsConfigEditor.save(pool, replacing: name, at: url, host: host)
    }
}
