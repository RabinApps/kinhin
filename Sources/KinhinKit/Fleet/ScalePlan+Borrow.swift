import Foundation

// ScalePlan — `runtimes.borrow_idle`: Apple container and Docker may use the part of the host another runtime's share
// leaves idle.
//
// A borrower gets what the host has left once every other runtime keeps its live and warm instances and, up to its own
// share, room for its queued jobs and `min_idle` floors. Nothing is preempted. Tart does not borrow, but with
// borrowing on its starts must fit in what the host really has free, so borrowed room is never handed out twice.
// Without `Input.borrow` the static count caps and the container pools' budget decide, as before.
extension ScalePlan {
    struct Borrow: Equatable {
        /// The host minus the reserve.
        var usable: RuntimeCapacity.Budget
        /// One instance of each runtime (named Apple container pools use their own shapes).
        var shapes: [RuntimeID: RuntimeCapacity.Budget]
        /// `docker.max_slots`, which still binds a borrowing Docker pool.
        var dockerMaxSlots = Int.max
    }

    static let borrowers: Set<RuntimeID> = [.appleContainer, .docker]

    /// The host left for new instances of `runtime` beside `records`.
    static func freeRoom(for runtime: RuntimeID, records: [VMRecord], input: Input) -> RuntimeCapacity.Budget {
        guard let borrow = input.borrow else { return .init(cpu: 0, memoryGB: 0) }
        // Warm VMs and pooled clones are taken from the input, whatever the caller's records hold.
        func isParked(_ record: VMRecord) -> Bool { record.phase == .warm || record.pooled == true }
        let live = records.filter { $0.phase.isActive && !isParked($0) }
        let parked = input.records.filter { $0.phase.isActive && isParked($0) }
        let borrowing = borrowers.contains(runtime)
        // A warm VM gives way to a Tart slot (claimed or evicted), but is never borrowed.
        let occupied = live + parked.filter { borrowing || $0.phase != .warm }
        var free = borrow.usable
        for record in occupied {
            let used = footprint(of: record, borrow: borrow, input: input)
            free.cpu -= used.cpu
            free.memoryGB -= used.memoryGB
        }
        guard borrowing else { return free }
        let unmet = unmetByPool(records: live, input: input)
        for lender in input.existingPools where lender != runtime && !input.heldRuntimes.contains(lender) {
            if lender == .appleContainer, !input.containerPools.isEmpty {
                let kept = keptForContainerPools(live: live, occupied: occupied, input: input)
                free.cpu -= kept.cpu
                free.memoryGB -= kept.memoryGB
                continue
            }
            guard let size = borrow.shapes[lender] else { continue }
            let floors = input.minIdle.keys.filter { $0.runtime == lender }
                .reduce(0) { $0 + idleShortfall($1, records: live, input: input) }
            let running = occupied.count { pool(of: $0, input: input) == lender }
            let parkedHere = parked.count { pool(of: $0, input: input) == lender }
            let warmShort = lender == .tart ? max(0, input.warmPool.values.reduce(0, +) - parkedHere) : 0
            // Never more than the lender's own share holds.
            let share = input.poolCaps[lender] ?? 0
            let kept = max(0, min(max(unmet[lender] ?? 0, floors) + warmShort, share - running))
            free.cpu -= kept * size.cpu
            free.memoryGB -= kept * size.memoryGB
        }
        return free
    }

    /// The room named container pools keep as a lender: each waiting or floored instance at its own pool's shape,
    /// within the pool's `max:` and what is left of the share they have. Largest first, so a big job keeps its room.
    private static func keptForContainerPools(
        live: [VMRecord], occupied: [VMRecord], input: Input
    ) -> RuntimeCapacity.Budget {
        let share = input.containerBudget ?? input.borrow?.usable ?? .init(cpu: 0, memoryGB: 0)
        let used = containerUsage(records: occupied, input: input)
        var room = RuntimeCapacity.Budget(cpu: share.cpu - used.cpu, memoryGB: share.memoryGB - used.memoryGB)
        var kept = RuntimeCapacity.Budget(cpu: 0, memoryGB: 0)
        let largestFirst = input.containerPools.sorted {
            ($1.value.cpus, $1.value.memoryGB, $0.key) < ($0.value.cpus, $0.value.memoryGB, $1.key)
        }
        for (name, shape) in largestFirst {
            let key = IdleKey(runtime: .appleContainer, pool: name)
            let running = occupied.count {
                pool(of: $0, input: input) == .appleContainer && containerPool(of: $0, input: input) == name
            }
            let need = max(
                containerPoolUnmet(name, records: live, input: input), idleShortfall(key, records: live, input: input))
            var wanted = min(need, (shape.max ?? Int.max) - running)
            while wanted > 0, shape.cpus <= room.cpu, shape.memoryGB <= room.memoryGB {
                room.cpu -= shape.cpus
                room.memoryGB -= shape.memoryGB
                kept.cpu += shape.cpus
                kept.memoryGB += shape.memoryGB
                wanted -= 1
            }
        }
        return kept
    }

    /// What the host has left beside `records`, with nothing kept for anyone's queue.
    private static func hostRoom(beside records: [VMRecord], input: Input) -> RuntimeCapacity.Budget {
        guard let borrow = input.borrow else { return .init(cpu: 0, memoryGB: 0) }
        return records.reduce(into: borrow.usable) { free, record in
            let used = footprint(of: record, borrow: borrow, input: input)
            free.cpu -= used.cpu
            free.memoryGB -= used.memoryGB
        }
    }

    private static func footprint(of record: VMRecord, borrow: Borrow, input: Input) -> RuntimeCapacity.Budget {
        let runtime = pool(of: record, input: input)
        // A started instance keeps its size through a resize.
        if let cpus = record.cpus, let memoryGB = record.memoryGB { return .init(cpu: cpus, memoryGB: memoryGB) }
        if runtime == .appleContainer, let named = input.containerPools[containerPool(of: record, input: input)] {
            return .init(cpu: named.cpus, memoryGB: named.memoryGB)
        }
        // Host runners take none of the budget: they have no shape here.
        return borrow.shapes[runtime] ?? .init(cpu: 0, memoryGB: 0)
    }

    /// `headroom` while borrowing: what fits in the free room, within the limits that are not shares.
    static func borrowedHeadroom(_ runtime: RuntimeID, records: [VMRecord], input: Input, reserved: Int) -> Int {
        guard let borrow = input.borrow, let size = borrow.shapes[runtime] else { return 0 }
        let fit = freeRoom(for: runtime, records: records, input: input).count(cpu: size.cpu, memoryGB: size.memoryGB)
        let running = records.count { pool(of: $0, input: input) == runtime } + reserved
        switch runtime {
        case .appleContainer: return fit
        case .docker: return max(0, min(fit, borrow.dockerMaxSlots - running))
        default: return max(0, min(fit, (input.poolCaps[runtime] ?? Int.max) - running))
        }
    }

    /// Borrowing moves the count caps with the room left, so the slot loop works them out again for every slot.
    static func refreshBorrowedCaps(
        _ caps: inout [RuntimeID: Int], running: [RuntimeID: Int], records: [VMRecord], input: Input,
        reserved: [RuntimeID: Int], exhausted: Set<RuntimeID>
    ) {
        guard input.borrow != nil else { return }
        for id in input.existingPools where id != .host && !exhausted.contains(id) {
            let room = headroom(id, records: records, input: input, reserved: reserved[id] ?? 0)
            caps[id] = (running[id] ?? 0) + room
        }
    }

    /// How many of the `unclaimed` warm VMs no longer fit the host beside the live instances and the planned slots:
    /// they give way, as they do to a count cap. A claimed one is counted once, as its slot.
    static func borrowedWarmOverflow(unclaimed: Int, slots: [Slot], input: Input) -> Int {
        guard let size = input.borrow?.shapes[.tart] else { return 0 }
        let live = input.records.filter { $0.phase.isActive && $0.phase != .warm }
        let planned = slots.enumerated().map { simulated($1, id: "plan-\($0)") }
        let fit = hostRoom(beside: live + planned, input: input).count(cpu: size.cpu, memoryGB: size.memoryGB)
        return max(0, unclaimed - fit)
    }

    /// Borrowing containers may hold Tart's share, so new warm VMs only take what the host really has free. The warm
    /// pool's own shortfall is not kept back from itself.
    static func borrowedWarmRoom(input: Input) -> Int {
        guard let size = input.borrow?.shapes[.tart] else { return .max }
        let active = input.records.filter { $0.phase.isActive }
        return hostRoom(beside: active, input: input).count(cpu: size.cpu, memoryGB: size.memoryGB)
    }
}
