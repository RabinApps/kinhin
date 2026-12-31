import Foundation

/// One pure scaling decision for a reconcile pass: how many instances to
/// start (and for which account and runtime) and which idle ones to delete.
///
/// The spawn target, the account and runtime choice, the per-pool caps, the
/// backoff holds and scale-down used to be four partial views of the same
/// question. They all read from here so they cannot disagree, and the whole
/// policy is testable without a fleet, a clock or any I/O.
///
/// Demand semantics differ per forge. Classic forges report *queued* jobs
/// only: a busy VM's job is no longer in the queue, so a busy VM covers none
/// of it. A scale-set forge (`Forge.queueIncludesRunning`) reports every
/// assigned job, running ones included, so there a busy VM covers its own job.
struct ScalePlan: Equatable {
    /// One instance to start.
    struct Slot: Equatable {
        var account: String
        var runtime: RuntimeID
        /// The Tart image a new instance clones: nil = the base image (or not Tart).
        var image: String? = nil
        /// A warm instance of `image` to bind instead of cloning.
        var claim: String? = nil
        /// The named container pool a new Apple container instance starts in: nil = the unnamed pool (or not
        /// Apple container). See `ScalePlan+ContainerPools`.
        var pool: String? = nil
        /// A `min_idle` top-up rather than queued demand (see `ScalePlan+MinIdle`).
        var idle = false
        /// The size its job asked for (`ScalePlan+Sized`); nil = the configured one.
        var size: SlotSize? = nil
    }

    struct Input {
        var records: [VMRecord]
        /// Jobs per account and pool (runtime) for this pass.
        var demand: [String: [RuntimeID: Int]]
        /// Accounts whose demand counts running jobs too (scale-set forges).
        var includesRunning: Set<String> = []
        /// Accounts with a working forge (candidates for a new instance).
        var attached: Set<String>
        /// Each account's queued jobs' created dates, oldest first, for first-in, first-out account choice.
        var queueDatesByAccount: [String: [RuntimeID: [Date]]] = [:]
        /// The same queue per account and named container pool or Tart image (`ScalePlan+Account`).
        var perAccount = PerAccount()
        /// Accounts whose queue could not be read this pass.
        var failedForges: Set<String> = []
        var runnersPerVM = 1
        /// Where an instance takes one job whatever `runnersPerVM` says.
        var singleRunner = SingleRunnerTargets()
        var minRunners = 0
        var maxRunners: Int
        /// Host-resource ceiling on concurrent instances.
        var capacityCap: Int
        /// Per-runtime partition caps; a runtime with no entry is uncapped.
        var poolCaps: [RuntimeID: Int] = [:]
        /// Runtimes backing off after repeated start failures.
        var heldRuntimes: Set<RuntimeID> = []
        /// Runtimes that have a configured pool.
        var existingPools: Set<RuntimeID>
        var defaultRuntime: RuntimeID
        /// Booted, unregistered instances to keep per Tart image, keyed by image name ("" = the base
        /// image). Absent or 0 = off.
        var warmPool: [String: Int] = [:]
        /// A warm instance older than this is recycled.
        var warmMaxAge: TimeInterval = 3600
        /// The size a Tart VM starts with now; a warm VM of another size is replaced. Nil: sizes are not compared.
        var warmShape: RuntimeCapacity.Budget?
        /// One instance of each runtime at the configured size, so one started larger counts for the room it takes.
        /// A runtime left out is counted per instance (named container pools have their own budget).
        var shapes: [RuntimeID: RuntimeCapacity.Budget] = [:]
        /// Queued Tart jobs per named or derived image; the base image takes the rest of the Tart demand.
        var imageDemand: [String: Int] = [:]
        /// Registered, idle instances to keep per pool and per Tart image (`min_idle`). Absent or 0 = off.
        var minIdle: [IdleKey: Int] = [:]
        /// Queued Apple container jobs per named container pool (`ScalePlan+ContainerPools`).
        var containerPoolDemand: [String: Int] = [:]
        /// The named container pools' shapes and caps, by name. Empty: the `container:` section is one pool, sized by
        /// `poolCaps` alone, exactly as before pools.
        var containerPools: [String: ContainerPoolShape] = [:]
        /// The pool an Apple container instance without a known pool counts as.
        var defaultContainerPool = ""
        /// The CPU and memory the named container pools share; nil = no limit beyond the count caps.
        var containerBudget: RuntimeCapacity.Budget?
        /// `runtimes.borrow_idle` (`ScalePlan+Borrow`); nil = off, or an unpartitioned fleet.
        var borrow: Borrow?
        /// Named container pools that may start nothing this pass (their image is not built; see `exclude`).
        var unavailableContainerPools: Set<String> = []
        /// The accounts whose runners stay outside the guest (`OutsideRunner`), each with the Tart images ("" = the base
        /// image) it may not use: they claim no warm instance, and start on Tart alone, or also in Apple or Docker
        /// containers (`ScalePlan+OutsideRunners`).
        var outsideRunners: [String: Set<String>] = [:]
        /// Whether those accounts' steps may also run in Apple containers (`KinhinConfig.outsideRunnersInContainers`).
        var outsideRunnersInContainers = false
        /// Whether they may also run in Docker containers on this Linux host (`KinhinConfig.outsideRunnersOnDocker`).
        var outsideRunnersOnDocker = false
        /// Runtimes holding a job the user pinned ("run next"), in the pins' priority order: while one has unmet
        /// demand it gets the next instance ahead of the runtime with the most unmet demand, the first listed first.
        var priorityPools: [RuntimeID] = []
        /// The Tart images the pinned jobs need, in pin order ("" = the base image). A new Tart instance clones the
        /// first one that still has unmet demand, so a pinned job's image is not outbid by a larger image's queue.
        var priorityImages: [String] = []
        /// Queued jobs that ask for their own size (`ScalePlan+Sized`); they are in none of the figures above.
        var sizedJobs: [SizedJob] = []
        /// What each runtime's sized instances may use, and its own share, which the first excludes only when it borrows.
        var jobBudgets: [RuntimeID: RuntimeCapacity.Budget] = [:]
        var jobShares: [RuntimeID: RuntimeCapacity.Budget] = [:]
        /// `docker.max_slots`, for sized Docker jobs.
        var dockerMaxSlots: Int?
        var now = Date()
    }

    /// Instances that should exist for the queue (published in the status).
    var desired: Int
    /// Instances to have in total after this pass's spawns.
    var target: Int
    var active: Int
    /// Unmet demand in instances, per pool.
    var unmetByPool: [RuntimeID: Int]
    /// Instances to start, in order.
    var slots: [Slot]
    /// Idle instances to delete.
    var scaleDown: [String]
    /// Warm instances bound to Tart slots instead of cloning, in slot order (each slot's `claim`).
    var claims: [String] { slots.compactMap(\.claim) }
    /// Warm instances to delete: stale, or in the way of a slot the cap needs.
    var evict: [String] = []
    /// Warm instances to start so each pool is full, per image ("" = the base image).
    var warmSpawn: [String: Int] = [:]
    /// A surplus exists but an unreadable queue holds the scale-down.
    var scaleDownHeld: Bool

    /// The plan for the jobs that take the configured size (`make` adds the others).
    static func ordinary(_ input: Input) -> ScalePlan {
        let cap = min(input.maxRunners, input.capacityCap)
        let desired = desiredCount(input)
        // Warm instances serve no demand by themselves (they have no account and are not
        // registered) and are evictable, so every demand figure below counts only live ones.
        let all = input.records.filter { $0.phase.isActive }
        // A pooled instance that is still cloning or booting is not yet a warm instance the
        // pool can claim and serve, but it already occupies one of its image's pool targets:
        // counting it either way is wrong, so it sits outside both groups. Otherwise one
        // pool pass sees nothing on its side and tops the pool up again, doubling clones.
        let pooledInFlight = all.filter { $0.pooled == true && $0.phase != .warm }
        let pooling = Set(pooledInFlight.map(\.id))
        let active = all.filter { $0.phase != .warm && !pooling.contains($0.id) }
        let warm = all.filter { $0.phase == .warm }.sorted { $0.createdAt < $1.createdAt }
        let unmet = unmetByPool(records: active, input: input)

        // A pool at its cap, backing off, or without a runtime cannot take
        // more instances, so its unmet demand must not inflate the target.
        // An in-flight pooled clone cannot be evicted to make room, so it is
        // reserved from both the per-pool and the global cap before any slot
        // is created (counting an evictable warm instance as free room here
        // would risk exceeding the cap; one extra spawn pass is the safe side).
        var reservedByPool: [RuntimeID: Int] = [:]
        for record in pooledInFlight { reservedByPool[Self.pool(of: record, input: input), default: 0] += 1 }
        var spawnable = 0
        for (pool, count) in unmet {
            spawnable += min(count, headroom(pool, records: active, input: input, reserved: reservedByPool[pool] ?? 0))
        }
        let reserved = reservedByPool.values.reduce(0, +)
        // A retiring instance fills none of `min_runners`: its replacement starts beside it.
        let retiring = active.count { $0.retiring == true }
        let target = min(cap - reserved, max(desired + retiring, active.count + spawnable))

        var plan = ScalePlan(
            desired: desired, target: target, active: active.count, unmetByPool: unmet, slots: [], scaleDown: [],
            scaleDownHeld: false)
        plan.slots = slots(count: target - active.count, active: active, input: input, reserved: reservedByPool)
        // `min_idle` top-ups take only the room the queue (and `min_runners`) left.
        let idle = idleTopUps(
            active: active, planned: plan.slots, room: cap - reserved - active.count - plan.slots.count,
            reserved: reservedByPool, input: input)
        plan.slots += idle
        plan.target += idle.count
        applyWarm(warm, to: &plan, live: active.count, inFlight: pooledInFlight, cap: cap, input: input)

        if active.count > desired + retiring {
            if input.failedForges.isEmpty {
                plan.scaleDown = scaleDown(active: active, surplus: active.count - desired - retiring, input: input)
            } else {
                plan.scaleDownHeld = true
            }
        }
        return plan
    }

    // MARK: - Warm pool

    /// Claims warm instances for the Tart slots, evicts the stale and the overflow, and tops the
    /// pool up when nothing else needs the slots. `inFlight` are pooled instances still cloning or
    /// booting for their image: they hold their pool target until they reach `.warm`, so the top-up
    /// leaves those targets alone (and reserves their room under the cap) instead of double-spawning.
    private static func applyWarm(
        _ warm: [VMRecord], to plan: inout ScalePlan, live: Int, inFlight: [VMRecord], cap: Int, input: Input
    ) {
        let stale = Set(warm.filter { isStale(warm: $0, input: input) }.map(\.id))
        let fresh = warm.filter { !stale.contains($0.id) }
        // A Tart slot binds the oldest fresh warm instance of its own image, if there is one.
        var claimed = Set<String>()
        for index in plan.slots.indices
        where plan.slots[index].runtime == .tart && input.outsideRunners[plan.slots[index].account] == nil {
            let image = plan.slots[index].image ?? ""
            guard let match = fresh.first(where: { ($0.image ?? "") == image && !claimed.contains($0.id) })
            else { continue }
            plan.slots[index].claim = match.id
            claimed.insert(match.id)
        }
        var evict = warm.filter { stale.contains($0.id) }.map(\.id)

        // Warm instances left after the claims still occupy slots: drop the surplus the cap cannot hold.
        let unclaimed = fresh.filter { !claimed.contains($0.id) }
        // The in-flight pooled clones still booting toward `.warm` occupy a slot when they land, so they count here too.
        // Warm VMs are Tart VMs, so the Tart partition must hold them as well (on most Macs it is Apple's limit of two
        // macOS VMs): the live Tart instances, the Tart slots, the warm VMs that stay and the in-flight clones.
        let oversized = oversizedSlots(
            input.records.filter { $0.phase.isActive && $0.phase != .warm && $0.pooled != true }, input: input)
        var overflow = live + plan.slots.count + unclaimed.count + inFlight.count + oversized - cap
        if let tartCap = input.poolCaps[.tart] {
            let tartLive = input.records.count {
                $0.phase.isActive && $0.phase != .warm && $0.pooled != true && pool(of: $0, input: input) == .tart
            }
            let tartSlots = plan.slots.count { $0.runtime == .tart }
            overflow = max(overflow, tartLive + tartSlots + unclaimed.count + inFlight.count + oversized - tartCap)
        }
        overflow = max(overflow, borrowedWarmOverflow(unclaimed: unclaimed.count, slots: plan.slots, input: input))
        var dropped = Set<String>()
        if overflow > 0 {
            dropped = Set(unclaimed.prefix(overflow).map(\.id))
            evict += dropped
        }
        plan.evict = evict

        let tart = RuntimeID.tart
        guard input.warmPool.values.contains(where: { $0 > 0 }), plan.slots.isEmpty, input.failedForges.isEmpty,
            input.existingPools.contains(tart), !input.heldRuntimes.contains(tart)
        else { return }
        // Warm instances that survive, per image: each pool tops up from its own count.
        var kept: [String: Int] = [:]
        for record in unclaimed where !dropped.contains(record.id) { kept[record.image ?? "", default: 0] += 1 }
        var incoming: [String: Int] = [:]
        for record in inFlight { incoming[record.image ?? "", default: 0] += 1 }
        let inFlightCount = inFlight.count
        let tartRunning = input.records.count { $0.phase.isActive && ($0.runtimeID ?? input.defaultRuntime) == tart }
        var room = min(
            cap - max(plan.target, live) - kept.values.reduce(0, +) - inFlightCount - oversized,
            (input.poolCaps[tart] ?? Int.max) - tartRunning - oversized)
        room = min(room, borrowedWarmRoom(input: input))
        // The base image first (its key sorts first), then named images in name order.
        for image in input.warmPool.keys.sorted() {
            let want = input.warmPool[image] ?? 0
            let spawn = max(0, min(want - (kept[image] ?? 0) - (incoming[image] ?? 0), room))
            if spawn > 0 {
                plan.warmSpawn[image] = spawn
                room -= spawn
            }
        }
    }

    // MARK: - Coverage

    /// Whether `record` covers queued demand of its account. Busy instances
    /// cover only demand that counts running jobs, and retiring ones none.
    static func covers(_ record: VMRecord, includesRunning: Set<String>) -> Bool {
        record.retiring != true && (record.phase != .busy || includesRunning.contains(record.platform ?? ""))
    }

    static func pool(of record: VMRecord, input: Input) -> RuntimeID {
        record.runtimeID ?? input.defaultRuntime
    }

    /// Unmet instances per pool: for each demand kind (queued-only, or
    /// including running) the instances its jobs need minus the instances of
    /// that kind that can serve them.
    static func unmetByPool(records: [VMRecord], input: Input) -> [RuntimeID: Int] {
        var jobs: [RuntimeID: [Bool: Int]] = [:]  // pool → includesRunning → jobs
        for (account, pools) in input.demand {
            let kind = input.includesRunning.contains(account)
            for (pool, count) in pools where count > 0 { jobs[pool, default: [:]][kind, default: 0] += count }
        }
        var supply: [RuntimeID: [Bool: Int]] = [:]
        for record in records {
            let kind = input.includesRunning.contains(record.platform ?? "")
            guard covers(record, includesRunning: input.includesRunning) else { continue }
            supply[pool(of: record, input: input), default: [:]][kind, default: 0] += 1
        }
        var result: [RuntimeID: Int] = [:]
        for (pool, byKind) in jobs {
            var unmet = 0
            let rpv = input.jobsPerInstance(pool)
            for (kind, count) in byKind {
                let wanted = Int(ceil(Double(count) / Double(rpv)))
                unmet += max(0, wanted - (supply[pool]?[kind] ?? 0))
            }
            if unmet > 0 { result[pool] = unmet }
        }
        // With a Tart `min_idle` (or images that differ in runners per VM), an idle runner of one image is no supply for another image's jobs.
        if let byImage = tartUnmetByImage(records: records, input: input), byImage > (result[.tart] ?? 0) {
            result[.tart] = byImage
        }
        // Nor is an idle runner of one container pool for another pool's jobs.
        if let byPool = containerUnmetByPool(records: records, input: input), byPool > (result[.appleContainer] ?? 0) {
            result[.appleContainer] = byPool
        }
        return result
    }

    /// How many more instances `pool` may take: the pool's cap minus the
    /// instances serving demand (`records`) and the reserved room (`reserved`)
    /// that in-flight pooled clones already hold.
    static func headroom(_ pool: RuntimeID, records: [VMRecord], input: Input, reserved: Int = 0) -> Int {
        guard input.existingPools.contains(pool), !input.heldRuntimes.contains(pool) else { return 0 }
        if input.borrow != nil, pool != .host {
            return borrowedHeadroom(pool, records: records, input: input, reserved: reserved)
        }
        let running = occupiedSlots(pool, records: records, input: input)
        return max(0, slotCap(pool, records: records, input: input) - running - reserved)
    }

    // MARK: - Spawn

    private static func slots(count: Int, active: [VMRecord], input: Input, reserved: [RuntimeID: Int] = [:]) -> [Slot]
    {
        guard count > 0 else { return [] }
        let totals = input.demand.mapValues { $0.values.reduce(0, +) }
        let queuedTart = input.demand.values.reduce(0) { $0 + ($1[.tart] ?? 0) }
        var sim = active
        var out: [Slot] = []
        // Runtimes that cannot take another instance although their count cap has room: Apple container when no
        // named pool's shape fits what is left of the budget.
        var exhausted: Set<RuntimeID> = []
        while out.count < count {
            // The pool with the most unmet demand within its capacity.
            let unmet = unmetByPool(records: sim, input: input)
            var caps = input.poolCaps
            for held in input.heldRuntimes.union(exhausted) { caps[held] = 0 }
            var running: [RuntimeID: Int] = [:]
            for record in sim { running[pool(of: record, input: input), default: 0] += 1 }
            countResized(caps: &caps, running: &running, records: sim, input: input)
            // The in-flight pooled clones already hold a slot in their pool.
            for (pool, count) in reserved { running[pool, default: 0] += count }
            refreshBorrowedCaps(
                &caps, running: running, records: sim, input: input, reserved: reserved, exhausted: exhausted)
            guard
                let chosen = selectRuntime(
                    unmet: unmet, active: running, caps: caps, fallback: input.defaultRuntime,
                    poolExists: input.existingPools.contains, priority: input.priorityPools)
            else { break }  // unmet demand but no pool may take another instance
            if input.heldRuntimes.contains(chosen) { break }  // every pool with demand is backing off
            if exhausted.contains(chosen) { break }  // the fallback runtime is out of room
            // A `min_runners` top-up ignores the count caps, but must not overfill the host.
            if topUpOverfills(chosen, records: sim, input: input, reserved: reserved[chosen] ?? 0) { break }
            // Beside a retiring instance it keeps to them too: `min_runners` may already fill the runtime's share.
            if unmet.isEmpty, sim.contains(where: { $0.retiring == true }),
                headroom(chosen, records: sim, input: input, reserved: reserved[chosen] ?? 0) == 0
            {
                break
            }

            // The image for a Tart slot.
            let image = chosen == .tart ? slotImage(records: sim, queuedTart: queuedTart, input: input) : nil
            // The named container pool for an Apple container slot; none fits: try the other runtimes.
            var pool: String?
            if chosen == .appleContainer, !input.containerPools.isEmpty {
                guard let picked = chooseContainerPool(records: sim, input: input) else {
                    exhausted.insert(.appleContainer)
                    continue
                }
                pool = picked
            }

            // The account comes last: the one whose queued jobs this pool or image can serve (`account(for:)`).
            let member = slotMember(chosen, image: image, pool: pool)
            let account = account(for: chosen, member: member, totals: totals, records: sim, input: input)
            out.append(Slot(account: account, runtime: chosen, image: image, pool: pool))
            sim.append(simulated(out[out.count - 1], id: "plan-\(out.count)"))
        }
        return out
    }

    /// The runtime for a new instance: among pools with unmet demand the one
    /// with the most, never beyond its capacity partition. Ties break
    /// alphabetically by runtime id; with no unmet demand anywhere, `fallback`
    /// wins (uncapped within the global target — the minRunners top-up).
    /// When pools carry unmet demand but none can take an instance (full,
    /// backing off, or administratively held), the result is nil: a fallback
    /// slot would be pure surplus beyond the queue, and the spawn path does
    /// not recheck a partition cap, so it must not start on a filled runtime.
    static func selectRuntime(
        unmet: [RuntimeID: Int], active: [RuntimeID: Int], caps: [RuntimeID: Int], fallback: RuntimeID,
        poolExists: (RuntimeID) -> Bool, priority: [RuntimeID] = []
    ) -> RuntimeID? {
        // A pinned job's runtime goes first: the first priority pool that has unmet demand and can take an instance.
        for pool in priority {
            if let pinned = best(
                unmet: unmet.filter { $0.key == pool }, active: active, caps: caps, poolExists: poolExists)
            {
                return pinned
            }
        }
        if let chosen = best(unmet: unmet, active: active, caps: caps, poolExists: poolExists) { return chosen }
        return unmet.isEmpty ? fallback : nil
    }

    /// The pool with the most unmet demand within its capacity (ties alphabetical); nil when none can take one.
    private static func best(
        unmet: [RuntimeID: Int], active: [RuntimeID: Int], caps: [RuntimeID: Int], poolExists: (RuntimeID) -> Bool
    ) -> RuntimeID? {
        var best: RuntimeID?
        var bestUnmet = -1
        for (id, count) in unmet.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            guard poolExists(id) else { continue }
            let cap = caps[id] ?? Int.max
            let running = active[id] ?? 0
            guard running < cap else { continue }  // partition exhausted
            let effective = min(count, cap - running)
            if effective > bestUnmet {
                bestUnmet = effective
                best = id
            }
        }
        return best
    }

    // MARK: - Scale down

    /// Idle (ready) instances beyond `desired`, oldest first, never one whose
    /// removal would leave its pool short of its queued jobs or its pool or
    /// image short of its `min_idle` floor, nor a retiring one (its own watch deletes it). The idle reclaim uses it too (`idleReclaimable`).
    static func scaleDown(active: [VMRecord], surplus: Int, input: Input) -> [String] {
        var remaining = active
        var surplus = surplus
        var doomed: [String] = []
        let idle = active.filter { $0.phase == .ready && $0.retiring != true }.sorted { $0.createdAt < $1.createdAt }
        for record in idle where surplus > 0 {
            let without = remaining.filter { $0.id != record.id }
            let poolID = pool(of: record, input: input)
            guard removalKeepsDemand(of: poolID, remaining: remaining, without: without, input: input),
                idleShortfall(idleKey(of: record, input: input), records: without, input: input) == 0
            else { continue }
            remaining = without
            doomed.append(record.id)
            surplus -= 1
        }
        return doomed
    }
}
