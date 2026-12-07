import Foundation

// Capacity — the fleet cap as a config asks for it. The engine, `kinhin
// doctor`/`status` and the Runtimes pane all size the fleet through here.
extension Capacity {
    /// The runtime a single-pool fleet runs on: Apple containers, else
    /// Docker slots, else Tart VMs.
    static func primaryRuntime(of config: KinhinConfig) -> RuntimeID {
        config.activeContainer != nil ? .appleContainer : config.activeDocker != nil ? .docker : .tart
    }

    /// The fleet cap for `config` on `host`: the primary runtime's instance
    /// shape and disk footprint (explicit `disk_gb`, else the runtime
    /// default), within the reserve and `max_runners`.
    public static func plan(for config: KinhinConfig, host: HostResources) -> Plan {
        let primary = primaryRuntime(of: config)
        let shape = RuntimeCapacity.shape(of: primary, in: config)
        return plan(
            host: host,
            vmCPU: shape.cpu,
            vmMemoryGB: shape.memoryGB,
            reservedCPU: config.reserve.cpu,
            reservedMemoryGB: config.reserve.memoryGB,
            diskPerVMGB: diskPerVMGB(of: config, runtime: primary),
            userMax: config.maxRunners
        )
    }

    /// The disk one new instance of `runtime` is planned with. Apple containers: the top-level `disk_gb` wins; else
    /// the named `pool`'s `disk_gb` (or, with no pool, the largest enabled pool's); else the default estimate. Every
    /// other runtime keeps the top-level `disk_gb` or its default. It sizes nothing: a container's root filesystem is
    /// not capped, so this changes how many instances are placed.
    static func diskPerVMGB(of config: KinhinConfig, runtime: RuntimeID, pool: String? = nil) -> Int {
        guard runtime == .appleContainer else {
            return ResourceProbe.effectiveDiskPerVMGB(diskGB: config.diskGB, runtime: runtime)
        }
        if let topLevel = config.diskGB { return max(0, topLevel) }
        let pools = config.container?.enabledPools ?? []
        let chosen = pool.map { name in pools.filter { $0.name == name } } ?? pools
        let sizes = chosen.map { ResourceProbe.effectiveDiskPerVMGB(diskGB: $0.diskGB, runtime: .appleContainer) }
        return sizes.max() ?? ResourceProbe.effectiveDiskPerVMGB(diskGB: nil, runtime: .appleContainer)
    }
}
