import Foundation

/// The job slots still open this pass: free ones on live instances, then new instances within the fleet cap, the
/// runtime partition, a container pool's `max:` and the budget the named pools share. Jobs claim in turn.
struct PlacementRoom {
    struct Key: Hashable {
        var runtime: RuntimeID
        var image: String?
        var pool: String?
    }

    private var input: ScalePlan.Input
    private var records: [VMRecord]
    /// Unclaimed job slots on live instances.
    private var free: [Key: Int] = [:]
    /// The live instances made for a job's own size that no job claimed yet.
    private var started: [Started: Int] = [:]

    private struct Started: Hashable {
        var account: String
        var key: Key
        var size: JobResources
    }

    /// `input` is read for its records, caps, held runtimes and container pool shapes; its demand is not used.
    init(input: ScalePlan.Input) {
        self.input = input
        // A stale warm VM is evicted by this pass, so it is neither a free slot nor in the way.
        records = input.records.filter { record in
            record.phase.isActive && !(record.phase == .warm && ScalePlan.isStale(warm: record, input: input))
        }
        for record in records where record.phase != .busy {
            let key = self.key(of: record)
            if let size = record.requested {
                started[Started(account: record.platform ?? "", key: key, size: size), default: 0] += 1
                continue
            }
            free[key, default: 0] += input.jobsPerInstance(key.runtime, image: key.image)
        }
    }

    private func key(of record: VMRecord) -> Key {
        let runtime = ScalePlan.pool(of: record, input: input)
        let pool = runtime == .appleContainer ? ScalePlan.containerPool(of: record, input: input) : ""
        return Key(
            runtime: runtime, image: runtime == .tart ? record.image : nil, pool: pool.isEmpty ? nil : pool)
    }

    /// Takes the instance that an earlier pass started for a job of `account` that asks for `size`; false when there is
    /// none. Its room is taken already, so such a job looks for it before it claims room.
    mutating func claimStarted(_ key: Key, size: JobResources, account: String) -> Bool {
        let started = Started(account: account, key: key, size: size)
        guard let count = self.started[started], count > 0 else { return false }
        self.started[started] = count - 1
        return true
    }

    /// Takes one job slot of `key`; false when there is none. A job with a size of its own shares no instance.
    mutating func claim(_ key: Key, size: JobResources? = nil) -> Bool {
        if size == nil, let count = free[key], count > 0 {
            free[key] = count - 1
            return true
        }
        guard records.count < min(input.maxRunners, input.capacityCap), !input.heldRuntimes.contains(key.runtime),
            ScalePlan.headroom(key.runtime, records: records, input: input) > 0
        else { return false }
        if key.runtime == .appleContainer, !input.containerPools.isEmpty,
            !ScalePlan.containerPoolFits(key.pool ?? input.defaultContainerPool, records: records, input: input)
        {
            return false
        }
        var record = VMRecord(id: "placement-\(records.count)", phase: .cloning)
        record.runtime = key.runtime.rawValue
        record.image = key.image
        record.pool = key.pool
        record.requested = size
        record.cpus = size?.cpus
        record.memoryGB = size?.memoryGB
        records.append(record)
        guard size == nil else { return true }
        free[key, default: 0] += input.jobsPerInstance(key.runtime, image: key.image) - 1
        return true
    }
}
