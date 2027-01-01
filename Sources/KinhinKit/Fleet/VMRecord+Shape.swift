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

    /// Gives this record the size a job asked for: its runner then serves that job alone.
    mutating func take(_ size: ScalePlan.SlotSize?) {
        guard let size else { return }
        requested = size.request
        cpus = size.cpus
        memoryGB = size.memoryGB
        runners = 1
    }

    /// The size its job asked for; nil = the configured one, whatever it is by now.
    var requestedSize: RuntimeCapacity.Budget? {
        guard requested != nil, let cpus, let memoryGB else { return nil }
        return .init(cpu: cpus, memoryGB: memoryGB)
    }
}

extension FleetEngine {
    /// Recovering a stopped Tart VM applies the configured size (`TartRuntime.provision`), so a record stamped with
    /// another size takes the new one. A running VM, and a container, keep the size they started with.
    func restampRecoveredVM(id: String) async throws {
        guard let record = store.all.first(where: { $0.id == id }), record.runtimeID == .tart, record.requested == nil,
            ScalePlan.isResized(record, shape: .init(cpu: config.vm.cpuCount, memoryGB: config.vm.memoryGB))
        else { return }
        // Its next VM is built to the size just written for the helper.
        if record.outsideRunner == true { return updateRecord(id) { $0.stampShape(from: config) } }
        guard
            // A failed listing fails the recovery: provisioning would otherwise resize the VM under a stale record.
            let vm = try await tart.list().first(where: { $0.name == id }),
            vm.status != "running"
        else { return }
        updateRecord(id) { $0.stampShape(from: config) }
    }
}
