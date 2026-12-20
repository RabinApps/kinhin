import Foundation

extension ScalePlan {
    /// The queue per account and member (a named container pool, or a Tart image, "" = the base image). Empty for a
    /// runtime without members, where the runtime-wide figures decide.
    struct PerAccount: Equatable {
        /// Queued Apple container jobs per account and named pool.
        var containerPools: [String: [String: Int]] = [:]
        /// Every account with Tart jobs, with its jobs per named or derived image; its other Tart jobs are the base
        /// image's.
        var images: [String: [String: Int]] = [:]
        /// Created dates per account and member, ordered as `queueDatesByAccount`.
        var dates: [String: [IdleKey: [Date]]] = [:]
    }

    /// Each account's queued jobs for the member `key`; nil when the queue is not known per account for it.
    static func accountDemand(_ key: IdleKey, input: Input) -> [String: Int]? {
        let jobs: [String: Int]
        if key.runtime == .appleContainer, !key.pool.isEmpty, !input.perAccount.containerPools.isEmpty {
            jobs = input.perAccount.containerPools.mapValues { $0[key.pool] ?? 0 }
        } else if key.runtime == .tart, !input.perAccount.images.isEmpty {
            jobs = Dictionary(
                uniqueKeysWithValues: input.perAccount.images.map { account, byImage in
                    guard key.image.isEmpty else { return (account, byImage[key.image] ?? 0) }
                    let named = byImage.filter { !$0.key.isEmpty }.values.reduce(0, +)
                    return (account, max((input.demand[account]?[.tart] ?? 0) - named, byImage[""] ?? 0))
                })
        } else {
            return nil
        }
        return jobs.filter { $0.value > 0 }
    }

    /// Instances the member `key` still needs, each account's jobs against its own free instances: a runner
    /// registered on one account cannot take another's job. An instance of no known account serves any of them.
    static func accountUnmet(_ key: IdleKey, records: [VMRecord], input: Input) -> Int? {
        guard let demand = accountDemand(key, input: input) else { return nil }
        var free: [String: Int] = [:]
        var unknown = 0
        for record in records
        where record.phase != .warm && covers(record, includesRunning: input.includesRunning)
            && idleKey(of: record, input: input) == key
        {
            if let account = record.platform { free[account, default: 0] += 1 } else { unknown += 1 }
        }
        let jobsPerInstance = input.jobsPerInstance(key)
        let unmet = demand.reduce(0) { total, entry in
            total + max(0, (entry.value + jobsPerInstance - 1) / jobsPerInstance - (free[entry.key] ?? 0))
        }
        return max(0, unmet - unknown)
    }

    /// The image a new Tart instance clones: the named or derived image with the most unmet queued
    /// jobs, else the base image (nil). Ties go to a derived image. `active` counts the instances
    /// that serve demand per image ("" = the base image).
    /// The empty key is never a candidate image — the synthesized default entry (from `image_labels:`
    /// or a Linux base) is base demand, not a cloneable name; its records already count under "",
    /// and a "" clone source would break `tart clone` and queue the job forever.
    ///
    /// `priority` (the pinned jobs' images, in pin order) comes first: the first of them with unmet demand is chosen.
    static func chooseImage(
        queuedTart: Int, byImage: [String: Int], active: [String: Int], priority: [String] = []
    ) -> String? {
        guard !byImage.isEmpty else { return nil }
        let derived = byImage.filter { !$0.key.isEmpty }
        let derivedTotal = derived.values.reduce(0, +)
        // Base demand: jobs on tart not matched to a named image, but never
        // fewer than what the synthesized default entry counted (it is a
        // subset of the same jobs, so the larger value is the honest one).
        let baseDemand = max(queuedTart - derivedTotal, byImage[""] ?? 0)
        let baseUnmet = baseDemand - (active[""] ?? 0)
        for image in priority {
            let unmet = image.isEmpty ? baseUnmet : (byImage[image] ?? 0) - (active[image] ?? 0)
            if unmet > 0 { return image.isEmpty ? nil : image }
        }
        var best: (image: String?, unmet: Int) = (nil, baseUnmet)
        for (image, count) in derived.sorted(by: { $0.key < $1.key }) {
            let unmet = count - (active[image] ?? 0)
            if unmet > 0, unmet >= best.unmet { best = (image, unmet) }
        }
        return best.unmet > 0 ? best.image : nil
    }

    /// The image a new Tart slot clones (`chooseImage`), by each account's own unmet jobs when they are known.
    static func slotImage(records: [VMRecord], queuedTart: Int, input: Input) -> String? {
        if imageAware(input), !input.perAccount.images.isEmpty {
            var unmet: [String: Int] = [:]
            for image in Set(input.imageDemand.keys).union([""]) {
                unmet[image] = accountUnmet(IdleKey(runtime: .tart, image: image), records: records, input: input)
            }
            return chooseImage(
                queuedTart: unmet.values.reduce(0, +), byImage: unmet, active: [:], priority: input.priorityImages)
        }
        var served: [String: Int] = [:]
        for record in records where pool(of: record, input: input) == .tart && servesImageDemand(record, input: input) {
            served[record.image ?? "", default: 0] += 1
        }
        return chooseImage(
            queuedTart: queuedTart, byImage: input.imageDemand, active: served, priority: input.priorityImages)
    }

    /// The member a slot belongs to; nil on a runtime without members.
    static func slotMember(_ runtime: RuntimeID, image: String?, pool: String?) -> IdleKey? {
        if runtime == .tart { return IdleKey(runtime: runtime, image: image ?? "") }
        return pool.map { IdleKey(runtime: runtime, pool: $0) }
    }

    /// The account for an instance of one member: only accounts with jobs queued for it, counted against its own
    /// instances, oldest job first. With none queued for it (a top-up), other members' jobs do not steer the choice:
    /// the account with the fewest instances gets it.
    private static func memberAccount(
        _ key: IdleKey, demand: [String: Int], records: [VMRecord], input: Input
    ) -> String {
        var all: [String: Int] = [:]
        var here: [String: Int] = [:]
        for record in records {
            guard let account = record.platform else { continue }
            // Every live instance counts toward the account's total, so a busy one still makes the account
            // bigger. Only instances that cover queued demand count toward this member's coverage.
            all[account, default: 0] += 1
            if covers(record, includesRunning: input.includesRunning), record.phase != .warm,
                idleKey(of: record, input: input) == key
            {
                here[account, default: 0] += 1
            }
        }
        let queued = input.attached.intersection(demand.keys)
        guard !queued.isEmpty else {
            return ForgeDemand.assignAccount(
                demand: [:], active: all, attached: input.accounts(servedBy: key.runtime, image: key.image))
        }
        let jobsPerInstance = input.jobsPerInstance(key)
        let covered = here.mapValues { $0 * jobsPerInstance }
        var oldest: [String: Date] = [:]
        for account in queued {
            guard let dates = input.perAccount.dates[account]?[key] else { continue }
            let next = covered[account] ?? 0
            if next < dates.count { oldest[account] = dates[next] }
        }
        return ForgeDemand.assignAccount(demand: demand, active: covered, attached: queued, oldest: oldest)
    }

    /// The account that gets the next instance on `runtime`, from the queue's point of view.
    ///
    /// Only accounts that have demand on `runtime` are candidates: the instance is registered with that account, so
    /// it must be able to serve a job there. Among them, demand and coverage are counted on `runtime` alone (an
    /// instance on another runtime cannot serve these jobs), and with queue dates the account whose next uncovered
    /// job on `runtime` was created earliest wins (first in, first out); "uncovered" advances as instances on
    /// `runtime` cover an account's jobs, so one slot never starves an account whose job is next in line. Without
    /// dates the account with the most unmet demand wins, as it always did. With no account queued on `runtime`,
    /// every account stays a candidate and the account-wide totals decide.
    ///
    /// A named container pool or Tart image (`member`) narrows all of this to that member (`memberAccount`).
    static func account(
        for runtime: RuntimeID, member: IdleKey? = nil, totals: [String: Int], records: [VMRecord], input: Input
    ) -> String {
        if let member, let demand = accountDemand(member, input: input) {
            return memberAccount(member, demand: demand, records: records, input: input)
        }
        var coverage: [String: Int] = [:]
        var onRuntime: [String: Int] = [:]
        for record in records {
            guard let account = record.platform else { continue }
            // A top-up with nothing queued compares total instances, busy ones included. Only instances that
            // cover queued demand count toward `onRuntime`.
            coverage[account, default: 0] += 1
            if covers(record, includesRunning: input.includesRunning), pool(of: record, input: input) == runtime {
                onRuntime[account, default: 0] += 1
            }
        }
        var attached = input.accounts(servedBy: runtime, image: member?.image ?? "")
        let narrowed = attached.intersection(input.demand.filter { ($0.value[runtime] ?? 0) > 0 }.keys)
        let queuedHere = !narrowed.isEmpty
        if queuedHere { attached = narrowed }
        var oldest: [String: Date] = [:]
        let jobsPerInstance = input.jobsPerInstance(runtime)
        for (account, byRuntime) in input.queueDatesByAccount {
            guard let dates = byRuntime[runtime] else { continue }
            let covered = (onRuntime[account] ?? 0) * jobsPerInstance
            if covered < dates.count { oldest[account] = dates[covered] }
        }
        return ForgeDemand.assignAccount(
            demand: queuedHere ? input.demand.mapValues { $0[runtime] ?? 0 } : totals,
            active: queuedHere ? onRuntime : coverage, attached: attached, oldest: oldest)
    }
}
