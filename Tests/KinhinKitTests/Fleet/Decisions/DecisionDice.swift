import Foundation

@testable import KinhinKit

/// Random numbers that are the same on every machine and with every Swift: SplitMix64. The standard library's own
/// `random(in:using:)` may draw differently after an update, which would change the recorded decisions.
struct DecisionDice {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    private mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// From `range.lowerBound` up to and without `range.upperBound`.
    mutating func roll(_ range: Range<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }

    /// True in `percent` of 100 cases.
    mutating func chance(_ percent: Int) -> Bool { roll(0..<100) < percent }

    mutating func pick<Element>(_ elements: [Element]) -> Element { elements[roll(0..<elements.count)] }

    /// Up to `most` different elements.
    mutating func some<Element: Hashable>(_ elements: [Element], most: Int) -> Set<Element> {
        var picked: Set<Element> = []
        for _ in 0..<roll(0..<most + 1) { picked.insert(pick(elements)) }
        return picked
    }

    /// Up to `most` keys, each with a value of its own.
    mutating func table<Key: Hashable, Value>(
        _ keys: [Key], most: Int, _ value: (inout DecisionDice) -> Value
    ) -> [Key: Value] {
        var table: [Key: Value] = [:]
        for _ in 0..<roll(0..<most + 1) { table[pick(keys)] = value(&self) }
        return table
    }
}

// MARK: - Any fleet, also ones no config leads to

extension DecisionDice {
    private static let accounts = ["github", "alpha", "beta"]
    private static let images = ["", "mac", "xcode"]
    private static let pools = ["big", "small"]
    private static let runtimes: [RuntimeID] = [.tart, .appleContainer, .docker, .host]
    /// The passes are a minute after the oldest record.
    static let epoch = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private mutating func size() -> RuntimeCapacity.Budget { .init(cpu: roll(0..<5), memoryGB: roll(0..<9)) }

    private mutating func dates() -> [Date] {
        (0..<roll(0..<4)).map { _ in Self.epoch.addingTimeInterval(TimeInterval(roll(0..<50))) }
    }

    private mutating func member() -> ScalePlan.IdleKey {
        switch roll(0..<3) {
        case 0: return .init(runtime: .tart, image: pick(Self.images))
        case 1: return .init(runtime: .appleContainer, pool: pick(Self.pools))
        default: return .init(runtime: pick(Self.runtimes))
        }
    }

    private mutating func record(_ index: Int) -> VMRecord {
        let phases: [VMPhase] = [.cloning, .booting, .registering, .ready, .ready, .ready, .busy, .warm, .deleting]
        // Each of its own age: two that began in the same moment have no order.
        let age = TimeInterval(index * 37 % 101)
        var record = VMRecord(
            id: "vm-\(index)", phase: pick(phases), createdAt: Self.epoch.addingTimeInterval(age))
        if chance(85) { record.platform = pick(Self.accounts) }
        if chance(90) { record.runtimeID = chance(50) ? .tart : pick(Self.runtimes) }
        if record.runtimeID == .tart, chance(50) { record.image = pick(Self.images.filter { !$0.isEmpty }) }
        if record.runtimeID == .appleContainer, chance(70) { record.pool = pick(Self.pools + ["gone"]) }
        if chance(40) {
            record.cpus = roll(1..<9)
            record.memoryGB = roll(1..<17)
        }
        if chance(15) { record.pooled = true }
        if chance(10) { record.retiring = true }
        return record
    }

    mutating func scaleInput() -> ScalePlan.Input {
        let count = roll(0..<9)
        let records = (0..<count).map { record($0) }
        var input = ScalePlan.Input(
            records: records,
            demand: table(Self.accounts, most: 3) { dice in
                dice.table(Self.runtimes, most: 3) { $0.roll(0..<6) }
            },
            attached: some(Self.accounts, most: 4), maxRunners: roll(0..<15), capacityCap: roll(0..<15),
            existingPools: some(Self.runtimes, most: 5), defaultRuntime: pick(Self.runtimes))
        input.now = Self.epoch.addingTimeInterval(60)
        input.minRunners = roll(0..<5)
        input.runnersPerVM = pick([1, 1, 2, 3])
        input.poolCaps = table(Self.runtimes, most: 4) { $0.roll(0..<7) }
        input.queueDatesByAccount = table(Self.accounts, most: 3) { dice in
            dice.table(Self.runtimes, most: 3) { $0.dates() }
        }
        if chance(20) { input.includesRunning = some(Self.accounts, most: 2) }
        if chance(15) { input.failedForges = some(Self.accounts, most: 2) }
        if chance(20) { input.heldRuntimes = some(Self.runtimes, most: 2) }
        if chance(30) { input.shapes = table(Self.runtimes, most: 3) { $0.size() } }
        if chance(40) { input.imageDemand = table(Self.images, most: 3) { $0.roll(0..<4) } }
        if chance(30) {
            input.priorityPools = Array(some(Self.runtimes, most: 2)).sorted { $0.rawValue < $1.rawValue }
            input.priorityImages = some(Self.images, most: 2).sorted()
        }
        if chance(40) { addMembers(to: &input) }
        if chance(40) {
            input.warmPool = table(Self.images, most: 3) { $0.roll(0..<4) }
            input.warmMaxAge = pick([3600, 30])
            if chance(30) { input.warmShape = size() }
        }
        if chance(35) { addContainerPools(to: &input) }
        if chance(25) {
            input.borrow = .init(
                usable: .init(cpu: roll(0..<40), memoryGB: roll(0..<80)),
                shapes: table(Self.runtimes, most: 4) { $0.size() }, dockerMaxSlots: chance(50) ? .max : roll(0..<6))
        }
        if chance(20) {
            input.outsideRunners = table(Self.accounts, most: 2) { $0.some(Self.images, most: 2) }
            input.outsideRunnersInContainers = chance(50)
            input.outsideRunnersOnDocker = chance(50)
        }
        return input
    }

    /// The same with jobs, and instances, that have a size of their own.
    mutating func sizedInput() -> ScalePlan.Input {
        var input = scaleInput()
        let sizes = (0..<3).map { _ in RuntimeCapacity.Budget(cpu: roll(1..<9), memoryGB: roll(1..<17)) }
        for index in input.records.indices where chance(30) {
            let request = request(for: pick(sizes))
            input.records[index].take(.init(request: request.0, of: request.1))
        }
        input.sizedJobs = (0..<roll(0..<6)).map { index in
            let runtime = pick(Self.runtimes.filter { $0 != .host })
            let (request, size) = request(for: pick(sizes))
            return .init(
                account: pick(Self.accounts), runtime: runtime,
                image: runtime == .tart && chance(50) ? pick(["mac", "xcode"]) : nil,
                pool: runtime == .appleContainer && !input.containerPools.isEmpty ? pick(Self.pools) : nil,
                request: request, size: size,
                enqueuedAt: chance(90) ? Self.epoch.addingTimeInterval(TimeInterval(roll(0..<50))) : nil,
                pin: chance(15) ? index : nil)
        }
        for runtime in Self.runtimes where chance(85) {
            input.jobBudgets[runtime] = .init(cpu: roll(0..<30), memoryGB: roll(0..<60))
            input.jobShares[runtime] = .init(cpu: roll(0..<20), memoryGB: roll(0..<40))
        }
        if chance(40) { input.dockerMaxSlots = roll(0..<5) }
        return input
    }

    private mutating func request(for size: RuntimeCapacity.Budget) -> (JobResources, RuntimeCapacity.Budget) {
        (JobResources(cpus: size.cpu, memoryGB: chance(80) ? size.memoryGB : nil), size)
    }

    private mutating func addMembers(to input: inout ScalePlan.Input) {
        input.perAccount = .init(
            containerPools: table(Self.accounts, most: 3) { dice in
                dice.table(Self.pools, most: 2) { $0.roll(0..<4) }
            },
            images: table(Self.accounts, most: 3) { dice in dice.table(Self.images, most: 3) { $0.roll(0..<4) } },
            dates: table(Self.accounts, most: 3) { dice in
                var dates: [ScalePlan.IdleKey: [Date]] = [:]
                for _ in 0..<dice.roll(0..<4) { dates[dice.member()] = dice.dates() }
                return dates
            })
        for _ in 0..<roll(0..<4) { input.minIdle[member()] = roll(0..<3) }
        if chance(40) {
            input.singleRunner = .init(
                runtimes: some(Self.runtimes, most: 2), images: some(Self.images, most: 2),
                macOSImages: chance(50) ? some(Self.images, most: 3) : nil)
        }
    }

    private mutating func addContainerPools(to input: inout ScalePlan.Input) {
        input.containerPools = [
            "big": .init(cpus: roll(0..<9), memoryGB: roll(0..<17), max: chance(40) ? roll(0..<4) : nil)
        ]
        if chance(70) { input.containerPools["small"] = .init(cpus: roll(0..<3), memoryGB: roll(0..<5), max: nil) }
        input.defaultContainerPool = pick(Self.pools + ["gone"])
        input.containerPoolDemand = table(Self.pools, most: 2) { $0.roll(0..<4) }
        if chance(60) { input.containerBudget = .init(cpu: roll(0..<20), memoryGB: roll(0..<40)) }
        if chance(25) { input.unavailableContainerPools = some(Self.pools, most: 1) }
    }

    mutating func slots() -> [ScalePlan.Slot] {
        (0..<roll(1..<7)).map { index in
            let runtime = pick(Self.runtimes)
            return ScalePlan.Slot(
                account: pick(Self.accounts), runtime: runtime,
                image: runtime == .tart && chance(50) ? "xcode" : nil,
                claim: runtime == .tart && chance(25) ? "vm-\(index)" : nil,
                pool: runtime == .appleContainer && chance(50) ? "big" : nil, idle: chance(20))
        }
    }
}
