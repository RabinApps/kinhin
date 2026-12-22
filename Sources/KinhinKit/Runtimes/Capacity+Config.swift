import Foundation

// Capacity — the fleet cap as a config asks for it. The engine, `kinhin
// doctor`/`status` and the Runtimes pane all size the fleet through here.
extension Capacity {
    /// The runtime a single-pool fleet runs on: Apple containers, else
    /// Docker slots, else Tart VMs.
    static func primaryRuntime(of config: KinhinConfig) -> RuntimeID {
        config.activeContainer != nil ? .appleContainer : config.activeDocker != nil ? .docker : .tart
    }

    /// The fleet cap for `config` on `host`. A single-pool fleet: the primary runtime's instance shape and disk
    /// footprint (explicit `disk_gb`, else the runtime default), within the reserve and `max_runners`. A fleet split
    /// by `runtimes:` instead sums what each runtime fits of its own budget share at its own shape (`partitionedPlan`),
    /// so a small Docker slot is never counted at a Tart VM's size.
    public static func plan(for config: KinhinConfig, host: HostResources) -> Plan {
        if RuntimeCapacity.isPartitioned(config) { return partitionedPlan(for: config, host: host) }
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

    /// The cap of a fleet split between runtimes: the sum of each runtime's own count (its budget share at its own
    /// slot shape, Docker also within `max_slots`), within `max_runners` and the free disk of the smallest instance.
    /// With `borrow_idle` Apple container and Docker may grow past their share (Tart never borrows), so each is counted against the whole usable host and the
    /// scale plan's borrow accounting keeps the total inside the reserve.
    static func partitionedPlan(for config: KinhinConfig, host: HostResources) -> Plan {
        var counts = RuntimeCapacity.caps(for: config, host: host)
        if let borrow = RuntimeCapacity.borrow(for: config, host: host) {
            for runtime in counts.keys where runtime != .tart {
                guard let shape = borrow.shapes[runtime] else { continue }
                var count = borrow.usable.count(cpu: shape.cpu, memoryGB: shape.memoryGB)
                if runtime == .docker { count = min(count, borrow.dockerMaxSlots) }
                counts[runtime] = count
            }
        }
        let total = counts.values.reduce(0, +)
        let footprints = counts.filter { $0.value > 0 }.map { diskPerVMGB(of: config, runtime: $0.key) }.filter {
            $0 > 0
        }
        let diskCap = footprints.min().map { host.freeDiskGB / $0 } ?? Int.max
        let summary = counts.keys.sorted { $0.rawValue < $1.rawValue }.map { "\($0.rawValue): \(counts[$0] ?? 0)" }
        var binding = "runtime budgets (\(summary.joined(separator: " · ")))"
        if diskCap < min(total, config.maxRunners) {
            binding = "free disk (\(footprints.min() ?? 0) GB per instance, \(host.freeDiskGB) GB free)"
        }
        if config.maxRunners < min(total, diskCap) { binding = "max_runners (\(config.maxRunners))" }
        return Plan(
            maxConcurrent: max(0, min(total, diskCap, config.maxRunners)), bindingConstraint: binding,
            fits: total > 0)
    }
}
