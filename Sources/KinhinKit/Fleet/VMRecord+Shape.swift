import Foundation

extension VMRecord {
    /// Records the CPUs and memory `config` gives an instance of this record's runtime and pool.
    mutating func stampShape(from config: KinhinConfig) {
        guard let runtime = runtimeID, runtime != .host else { return }
        if runtime == .appleContainer, let name = pool,
            let named = config.container?.pools.first(where: { $0.name == name })
        {
            cpus = named.cpus
            memoryGB = named.memoryGB
            return
        }
        let shape = RuntimeCapacity.shape(of: runtime, in: config)
        cpus = shape.cpu
        memoryGB = shape.memoryGB
    }
}
