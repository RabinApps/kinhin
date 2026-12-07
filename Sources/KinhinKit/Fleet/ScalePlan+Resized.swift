import Foundation

// ScalePlan — counting instances started at another size. The count caps are sized from the configured shape, so after
// a shrink an older, larger instance takes more than one of those slots.
extension ScalePlan {
    /// The runtimes whose instances are capped by count, each at its configured shape.
    static func countedShapes(of config: KinhinConfig) -> [RuntimeID: RuntimeCapacity.Budget] {
        var runtimes: [RuntimeID] = [.tart, .docker]
        if config.container?.pools.isEmpty ?? true { runtimes.append(.appleContainer) }
        return Dictionary(
            uniqueKeysWithValues: runtimes.map {
                let shape = RuntimeCapacity.shape(of: $0, in: config)
                return ($0, RuntimeCapacity.Budget(cpu: shape.cpu, memoryGB: shape.memoryGB))
            })
    }

    /// The slots of the configured shape that `runtime`'s instances among `records` take: at least one each.
    static func occupiedSlots(_ runtime: RuntimeID, records: [VMRecord], input: Input) -> Int {
        let mine = records.filter { pool(of: $0, input: input) == runtime }
        guard let shape = input.shapes[runtime], shape.cpu > 0, shape.memoryGB > 0 else { return mine.count }
        let cpus = mine.reduce(0) { $0 + ($1.cpus ?? shape.cpu) }
        let memoryGB = mine.reduce(0) { $0 + ($1.memoryGB ?? shape.memoryGB) }
        return max(mine.count, (cpus + shape.cpu - 1) / shape.cpu, (memoryGB + shape.memoryGB - 1) / shape.memoryGB)
    }

    /// The cap `occupiedSlots` is held against: the runtime's share, else, only while a larger instance is running,
    /// the fleet's capacity.
    static func slotCap(_ runtime: RuntimeID, records: [VMRecord], input: Input) -> Int {
        if let cap = input.poolCaps[runtime] { return cap }
        let count = records.count { pool(of: $0, input: input) == runtime }
        return occupiedSlots(runtime, records: records, input: input) > count ? input.capacityCap : Int.max
    }

    /// Whether one more `runtime` instance would overfill where the count caps alone would not stop it: when
    /// borrowing, and while a larger instance is running.
    static func topUpOverfills(_ runtime: RuntimeID, records: [VMRecord], input: Input, reserved: Int) -> Bool {
        guard runtime != .host else { return false }
        if input.borrow != nil { return headroom(runtime, records: records, input: input) == 0 }
        let count = records.count { pool(of: $0, input: input) == runtime }
        guard occupiedSlots(runtime, records: records, input: input) > count else { return false }
        return headroom(runtime, records: records, input: input, reserved: reserved) == 0
    }

    /// Puts the slot loop's `caps` and `running` counts in the same slots `headroom` uses. A held runtime stays at 0.
    static func countResized(
        caps: inout [RuntimeID: Int], running: inout [RuntimeID: Int], records: [VMRecord], input: Input
    ) {
        for id in input.shapes.keys {
            let cap = slotCap(id, records: records, input: input)
            if caps[id] == nil, cap != Int.max { caps[id] = cap }
            if running[id] != nil { running[id] = occupiedSlots(id, records: records, input: input) }
        }
    }
}
