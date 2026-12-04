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

extension FleetEngine {
    /// Recovering a stopped Tart VM applies the configured size (`TartRuntime.provision`), so a record stamped with
    /// another size takes the new one. A running VM, and a container, keep the size they started with.
    func restampRecoveredVM(id: String) async {
        guard let record = store.all.first(where: { $0.id == id }), record.runtimeID == .tart,
            ScalePlan.isResized(record, shape: .init(cpu: config.vm.cpuCount, memoryGB: config.vm.memoryGB)),
            // try?: a failed listing leaves the record as it was; provisioning reports tart errors itself.
            let existing = try? await tart.list(), let vm = existing.first(where: { $0.name == id }),
            vm.status != "running"
        else { return }
        updateRecord(id) { $0.stampShape(from: config) }
    }
}
