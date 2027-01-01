import Foundation

// ScalePlan — jobs that ask for their own CPUs and memory (`job_resources:`), one instance each.
//
// Such an instance takes room but serves no ordinary demand, which is how a retiring one already counts, so the
// ordinary plan runs unchanged beside them. A sized job older than the ordinary jobs still waiting for its runtime goes
// before them, and keeps its room free while it does not fit yet, so a stream of small jobs cannot hold it out for ever.
// A younger one takes what they leave.
extension ScalePlan {
    /// One queued job with a size of its own.
    struct SizedJob: Equatable {
        var account: String
        var runtime: RuntimeID
        /// The Tart image it needs: nil = the base image (or not Tart).
        var image: String? = nil
        /// Its named container pool: nil = the unnamed one (or not Apple container).
        var pool: String? = nil
        /// What it asked for, and the whole size that comes to.
        var request: JobResources
        var size: RuntimeCapacity.Budget
        /// Nil when the forge gives no date: it then counts as the oldest.
        var enqueuedAt: Date? = nil
        /// Its place among the pinned jobs ("run next"); nil when it is not pinned.
        var pin: Int? = nil

        var slot: Slot {
            Slot(account: account, runtime: runtime, image: image, pool: pool, size: .init(request: request, of: size))
        }
    }

    /// The size a slot's instance starts with, when a job asked for one.
    struct SlotSize: Equatable, Encodable {
        var request: JobResources
        var cpus: Int
        var memoryGB: Int

        init(request: JobResources, of size: RuntimeCapacity.Budget) {
            self.request = request
            cpus = size.cpu
            memoryGB = size.memoryGB
        }
    }

    /// Which sized instances a job may run on: the runner's account, target and size labels all have to match.
    private struct SizedKey: Hashable {
        var account: String
        var member: IdleKey
        var request: JobResources
    }

    private static func key(of record: VMRecord, input: Input) -> SizedKey? {
        guard let request = record.requested else { return nil }
        return SizedKey(account: record.platform ?? "", member: idleKey(of: record, input: input), request: request)
    }

    static func make(_ input: Input) -> ScalePlan {
        guard !input.sizedJobs.isEmpty || input.records.contains(where: { $0.requested != nil }) else {
            return ordinary(input)
        }
        let live = input.records.filter { $0.phase.isActive }
        let (waiting, surplus) = matched(live, input: input)
        // What the ordinary plan sees: the sized instances only take room.
        var rest = input
        rest.sizedJobs = []
        rest.records = input.records.map(asRoomOnly)

        let ahead = goesFirst(among: waiting, input: rest)
        var slots: [Slot] = []
        var yielded: [String] = []
        var reserved: Set<RuntimeID> = []
        var younger: [SizedJob] = []
        for job in waiting {
            guard ahead(job) else {
                younger.append(job)
                continue
            }
            if fits(job, beside: planned(rest.records, warmGivesWay: true), input: rest) {
                slots.append(job.slot)
                rest.records.append(asRoomOnly(simulated(job.slot, id: "sized-\(slots.count)")))
                continue
            }
            // One reservation per runtime; a job that needs room lent by another runtime holds nothing back.
            guard canStart(on: job.runtime, input: rest), withinShare(job, input: rest),
                reserved.insert(job.runtime).inserted
            else { continue }
            let idle = idleInTheWay(of: job, input: rest)
            yielded += idle
            for index in rest.records.indices where idle.contains(rest.records[index].id) {
                rest.records[index].retiring = true
            }
            rest.records.append(asRoomOnly(simulated(job.slot, id: "reserved-\(job.runtime.rawValue)")))
        }

        var plan = ordinary(rest)
        plan.slots = slots + plan.slots
        rest.records += plan.slots.dropFirst(slots.count).enumerated().map { simulated($1, id: "plan-\($0)") }
        // A warm instance the ordinary plan claims is counted as its slot, one it evicts is gone.
        let gone = Set(plan.claims + plan.evict)
        rest.records.removeAll { gone.contains($0.id) }
        let incoming = plan.warmSpawn.values.reduce(0, +)
        for job in younger where incoming == 0 {
            guard fits(job, beside: planned(rest.records, warmGivesWay: false), input: rest) else { continue }
            plan.slots.append(job.slot)
            rest.records.append(asRoomOnly(simulated(job.slot, id: "younger-\(plan.slots.count)")))
        }

        plan.active = live.count { $0.phase != .warm && $0.pooled != true }
        plan.target = plan.active + plan.slots.count
        plan.desired = min(input.maxRunners, plan.desired + input.sizedJobs.count)
        for job in waiting { plan.unmetByPool[job.runtime, default: 0] += 1 }
        if input.failedForges.isEmpty {
            plan.scaleDown += yielded + surplus
        } else if !surplus.isEmpty {
            plan.scaleDownHeld = true
        }
        return plan
    }

    // MARK: - Matching

    /// The sized jobs no instance is there for, first in line first, and the idle sized instances no job needs.
    private static func matched(_ live: [VMRecord], input: Input) -> (waiting: [SizedJob], surplus: [String]) {
        var free: [SizedKey: [VMRecord]] = [:]
        for record in live where covers(record, includesRunning: input.includesRunning) {
            if let key = key(of: record, input: input) { free[key, default: []].append(record) }
        }
        var waiting: [SizedJob] = []
        for job in inLine(input.sizedJobs) {
            let key = SizedKey(
                account: job.account, member: idleKey(of: simulated(job.slot, id: ""), input: input),
                request: job.request)
            guard var instances = free[key], !instances.isEmpty else {
                waiting.append(job)
                continue
            }
            // The one furthest along covers it, so a spare one that is still idle is what goes.
            instances.sort { ($0.phase == .ready ? 1 : 0, $1.createdAt) < ($1.phase == .ready ? 1 : 0, $0.createdAt) }
            instances.removeLast()
            free[key] = instances
        }
        let surplus = free.values.joined().filter { $0.phase == .ready }.sorted { $0.createdAt < $1.createdAt }
        return (waiting, surplus.map(\.id))
    }

    /// Pinned jobs in pin order, then first in, first out. A job without a date counts as the oldest.
    private static func inLine(_ jobs: [SizedJob]) -> [SizedJob] {
        jobs.enumerated().sorted { a, b in
            let (x, y) = (a.element, b.element)
            if x.pin != y.pin { return (x.pin ?? .max) < (y.pin ?? .max) }
            let (p, q) = (x.enqueuedAt ?? .distantPast, y.enqueuedAt ?? .distantPast)
            return p == q ? a.offset < b.offset : p < q
        }.map(\.element)
    }

    /// Whether a job goes before the ordinary jobs: a pinned one does, and one at least as old as the oldest ordinary
    /// job still waiting for its runtime.
    private static func goesFirst(among waiting: [SizedJob], input: Input) -> (SizedJob) -> Bool {
        let live = input.records.filter { $0.phase.isActive && $0.phase != .warm && $0.pooled != true }
        let unmet = unmetByPool(records: live, input: input)
        var oldest: [RuntimeID: Date] = [:]
        for runtime in Set(waiting.map(\.runtime)) {
            guard let count = unmet[runtime] else { continue }
            let dates = input.queueDatesByAccount.values.flatMap { $0[runtime] ?? [] }.sorted()
            // The covered jobs are the oldest ones; undated jobs cannot be compared, so they never go before.
            let open = count * input.jobsPerInstance(runtime)
            if !dates.isEmpty { oldest[runtime] = dates[max(0, dates.count - open)] }
        }
        return { job in
            guard job.pin == nil, let enqueuedAt = job.enqueuedAt, let first = oldest[job.runtime] else { return true }
            return enqueuedAt <= first
        }
    }

    /// `input` with its sized instances counted as room only, and the idle ones no queued job needs.
    static func withoutSized(_ input: Input) -> (input: Input, surplus: [String]) {
        let surplus = matched(input.records.filter { $0.phase.isActive }, input: input).surplus
        var rest = input
        rest.records = input.records.map(asRoomOnly)
        return (rest, surplus)
    }

    // MARK: - Room

    /// `record` as the ordinary plan counts it: a sized one takes its room and serves nothing.
    private static func asRoomOnly(_ record: VMRecord) -> VMRecord {
        guard record.requested != nil else { return record }
        var record = record
        record.retiring = true
        return record
    }

    /// The instances that take room: with `warmGivesWay` not the warm ones, which are evicted for a slot.
    private static func planned(_ records: [VMRecord], warmGivesWay: Bool) -> [VMRecord] {
        records.filter { $0.phase.isActive && !(warmGivesWay && $0.phase == .warm) }
    }

    private static func canStart(on runtime: RuntimeID, input: Input) -> Bool {
        input.existingPools.contains(runtime) && !input.heldRuntimes.contains(runtime)
    }

    /// Whether an instance for `job` fits beside `records`, by CPU and memory and not by the count caps, which are
    /// made for the configured size.
    private static func fits(_ job: SizedJob, beside records: [VMRecord], input: Input) -> Bool {
        guard canStart(on: job.runtime, input: input), records.count < input.maxRunners else { return false }
        let mine = records.filter { pool(of: $0, input: input) == job.runtime }
        if job.runtime == .docker, let slots = input.dockerMaxSlots, mine.count >= slots { return false }
        if job.runtime == .appleContainer, !input.containerPools.isEmpty {
            let name = containerPool(of: simulated(job.slot, id: ""), input: input)
            if input.unavailableContainerPools.contains(name) { return false }
            let running = mine.count { containerPool(of: $0, input: input) == name }
            if let max = input.containerPools[name]?.max, running >= max { return false }
        }
        let free: RuntimeCapacity.Budget
        if input.borrow != nil {
            free = freeRoom(for: job.runtime, records: records, input: input)
        } else {
            guard let budget = input.jobBudgets[job.runtime] else { return false }
            free = mine.reduce(into: budget) { left, record in
                let used = size(of: record, input: input)
                left.cpu -= used.cpu
                left.memoryGB -= used.memoryGB
            }
        }
        return job.size.cpu <= free.cpu && job.size.memoryGB <= free.memoryGB
    }

    private static func size(of record: VMRecord, input: Input) -> RuntimeCapacity.Budget {
        let runtime = pool(of: record, input: input)
        var shape = input.shapes[runtime] ?? .init(cpu: 0, memoryGB: 0)
        if runtime == .appleContainer, let named = input.containerPools[containerPool(of: record, input: input)] {
            shape = .init(cpu: named.cpus, memoryGB: named.memoryGB)
        }
        return .init(cpu: record.cpus ?? shape.cpu, memoryGB: record.memoryGB ?? shape.memoryGB)
    }

    /// Whether `job` fits its runtime's own share, so that room for it comes free as that runtime's instances finish.
    private static func withinShare(_ job: SizedJob, input: Input) -> Bool {
        guard let share = input.jobShares[job.runtime] else { return false }
        return job.size.cpu <= share.cpu && job.size.memoryGB <= share.memoryGB
    }

    /// The idle ordinary instances (a `min_runners` or `min_idle` floor, which would otherwise stay for ever) whose
    /// removal makes room for `job`, oldest first; none when that would not be enough yet.
    private static func idleInTheWay(of job: SizedJob, input: Input) -> [String] {
        guard input.failedForges.isEmpty else { return [] }
        var remaining = planned(input.records, warmGivesWay: true)
        var chosen: [String] = []
        let idle = remaining.filter { $0.phase == .ready && $0.retiring != true }.sorted { $0.createdAt < $1.createdAt }
        for record in idle {
            let without = remaining.filter { $0.id != record.id }
            guard
                removalKeepsDemand(
                    of: pool(of: record, input: input), remaining: remaining, without: without, input: input)
            else { continue }
            remaining = without
            chosen.append(record.id)
            guard fits(job, beside: remaining, input: input) else { continue }
            // Keep those that turned out not to be in the way (another runtime's, say).
            for id in chosen {
                guard let kept = idle.first(where: { $0.id == id }),
                    fits(job, beside: remaining + [kept], input: input)
                else { continue }
                remaining.append(kept)
                chosen.removeAll { $0 == id }
            }
            return chosen
        }
        return []
    }

    // MARK: - For the ordinary plan

    /// How many more instances of the configured size the sized ones take than there are of them, so the warm pool
    /// gives way to a large one.
    static func oversizedSlots(_ records: [VMRecord], input: Input) -> Int {
        guard records.contains(where: { $0.requested != nil }) else { return 0 }
        return occupiedSlots(.tart, records: records, input: input)
            - records.count { pool(of: $0, input: input) == .tart }
    }
}
