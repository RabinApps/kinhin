import Foundation

/// The queue as the status publishes it: oldest-created first, with the forge each job came from.
extension FleetEngine {
    /// A pass's queue, merged across forges.
    struct QueueSnapshot {
        /// Waiting jobs, first-in first-out, positions filled (capped at `FleetStatus.queuedJobsLimit`).
        var entries: [FleetJobsReport.Entry]
        /// Waiting jobs per forge account (every job, not only the capped head).
        var byForge: [String: Int]
        /// Each account's jobs' created dates per runtime, for the scale plan's first-in first-out account choice:
        /// jobs a scale-set runner already took first (their runners count as coverage), then the waiting jobs
        /// oldest first, so advancing past the covered prefix lands on the oldest job that is still waiting.
        var datesByForge: [String: [RuntimeID: [Date]]]
        /// The same per account and named container pool or Tart image.
        var datesByMember: [String: [ScalePlan.IdleKey: [Date]]] = [:]
        /// Every waiting job in first-in, first-out order, before the display cap: a pinned job past the cap still
        /// lists and still counts for runtime priority.
        var all: [FleetJobsReport.Entry] = []
        /// The id of every waiting job (not only the capped head): a pin is dropped when its id leaves this set.
        var waitingIDs: Set<String> = []
    }

    /// Fold each forge's (already FIFO-ordered) jobs into one queue. A job a scale-set runner already took is
    /// counted in demand but is not waiting, so it is left out here.
    static func queueSnapshot(
        _ perForge: [(account: String, jobs: [ForgeJob])], runtime: (ForgeJob) -> RuntimeID,
        member: (String, ForgeJob) -> ScalePlan.IdleKey? = { _, _ in nil },
        image: (String, ForgeJob) -> String? = { _, _ in nil },
        unservable: (String, ForgeJob) -> String? = { _, _ in nil }
    ) -> QueueSnapshot {
        var entries: [FleetJobsReport.Entry] = []
        var byForge: [String: Int] = [:]
        var dates: [String: [RuntimeID: [Date]]] = [:]
        var memberDates: [String: [ScalePlan.IdleKey: [Date]]] = [:]
        var ids: Set<String> = []
        for (account, jobs) in perForge {
            let waiting = jobs.filter { !$0.isAssigned }
            byForge[account] = waiting.count
            // A job no image can run (see `unservable`) is shown but is no demand, so it has no place in the dates.
            // One with a size of its own is planned by itself (`ScalePlan.SizedJob`).
            let counted = jobs.filter { $0.resources == nil && unservable(account, $0) == nil }
            // Per runtime, since an instance only serves jobs routed to its own runtime.
            let byRuntime = orderedDates(counted) { runtime($0) }
            if !byRuntime.isEmpty { dates[account] = byRuntime }
            let byMember = orderedDates(counted) { member(account, $0) }
            if !byMember.isEmpty { memberDates[account] = byMember }
            for job in waiting {
                let id = job.queueKey(account: account)
                ids.insert(id)
                entries.append(
                    FleetJobsReport.Entry(
                        name: job.name, repo: job.repository, forge: account,
                        enqueuedAt: job.correlation?.enqueuedAt, id: id, pool: runtime(job).rawValue,
                        image: image(account, job), unservable: unservable(account, job),
                        resources: job.resources?.asked))
            }
        }
        let ordered = FleetJobsReport.fifo(entries)
        return QueueSnapshot(
            entries: Array(ordered.prefix(FleetStatus.queuedJobsLimit)), byForge: byForge, datesByForge: dates,
            datesByMember: memberDates, all: ordered, waitingIDs: ids)
    }

    /// `jobs`' created dates per `key`: taken jobs first, then waiting ones, each oldest first. An undated taken job
    /// still occupies a runner, so it keeps its place (as the oldest).
    private static func orderedDates<Key: Hashable>(_ jobs: [ForgeJob], key: (ForgeJob) -> Key?) -> [Key: [Date]] {
        var taken: [Key: [Date]] = [:]
        var waiting: [Key: [Date]] = [:]
        for job in jobs {
            guard let key = key(job) else { continue }
            if job.isAssigned {
                taken[key, default: []].append(job.correlation?.enqueuedAt ?? .distantPast)
            } else if let created = job.correlation?.enqueuedAt {
                waiting[key, default: []].append(created)
            }
        }
        return Dictionary(
            uniqueKeysWithValues: Set(taken.keys).union(waiting.keys).map { key in
                (key, (taken[key] ?? []).sorted() + (waiting[key] ?? []).sorted())
            })
    }

    /// The named container pool or Tart image a queued job waits for; nil on a runtime without members.
    static func queueMember(
        _ job: ForgeJob, account: String, model: RuntimeConfigModel, imageOfJob: [String: String]
    ) -> ScalePlan.IdleKey? {
        switch model.runtime(for: job) {
        case .tart:
            return .init(runtime: .tart, image: imageOfJob[job.queueKey(account: account)] ?? "")
        case .appleContainer where !model.containerPools.isEmpty:
            return model.containerPools.pool(for: job.labels).map { .init(runtime: .appleContainer, pool: $0.name) }
        default:
            return nil
        }
    }

    /// Running jobs with a job two forges both reported counted once: the same runner, job and repository.
    /// Jobs with no runner name cannot be told apart, so they all stay.
    static func deduplicated(_ jobs: [RunningJob]) -> [RunningJob] {
        var seen: Set<String> = []
        return jobs.filter { job in
            guard let runner = job.runnerName else { return true }
            return seen.insert("\(runner)\u{1F}\(job.name)\u{1F}\(job.repository ?? "")").inserted
        }
    }

    /// The order in which accounts claim a job several of them report: accounts `strict` does not refuse first (a
    /// refused account's jobs are no demand), then repo-scoped before org-scoped (the narrower account), then by name.
    static func repeatPrecedence(_ accounts: [(account: String, refused: Bool, orgScope: Bool)]) -> [Int] {
        accounts.indices.sorted { lhs, rhs in
            let (a, b) = (accounts[lhs], accounts[rhs])
            if a.refused != b.refused { return !a.refused }
            if a.orgScope != b.orgScope { return !a.orgScope }
            return a.account < b.account
        }
    }

    /// `jobs` without a waiting job an earlier account (in `seen`) already reported: the same repository and job id.
    /// Jobs with no job id, and jobs a scale-set runner already took, stay: nothing tells them apart.
    static func droppingRepeats(_ jobs: [ForgeJob], seen: inout Set<String>) -> [ForgeJob] {
        var mine: Set<String> = []
        let kept = jobs.filter { job in
            guard !job.isAssigned, let id = job.correlation?.jobID, let repo = job.repository else { return true }
            mine.insert("\(repo)\u{1F}\(id)")
            return !seen.contains("\(repo)\u{1F}\(id)")
        }
        seen.formUnion(mine)
        return kept
    }

    /// Marks the pinned jobs and lists them first, in pin order (each keeps its first-in, first-out `position`). A
    /// pin whose job left the queue is dropped; a pass with an unreadable queue keeps every pin, so an outage never
    /// reads as "the job started". Returns the runtimes holding a pinned job, in priority order, for the scale plan.
    func applyPins(to queue: inout QueueSnapshot, failedForges: Set<String>) -> [RuntimeID] {
        let pins = queuePins.withLock { pins -> [String] in
            if failedForges.isEmpty { pins.removeAll { !queue.waitingIDs.contains($0) } }
            return pins
        }
        // From every waiting job, not the capped head: a pinned job past the cap still lists first and still counts.
        let byID = Dictionary(
            queue.all.compactMap { entry in entry.id.map { ($0, entry) } }, uniquingKeysWith: { first, _ in first })
        let pinned = pins.compactMap { byID[$0] }.map { entry -> FleetJobsReport.Entry in
            var marked = entry
            marked.pinned = true
            return marked
        }
        let pinnedIDs = Set(pins)
        let rest = queue.all.filter { entry in entry.id.map { !pinnedIDs.contains($0) } ?? true }
        // Pinned jobs sort first, so the cap trims unpinned ones; runtime priority below still counts every pin.
        queue.entries = Array((pinned + rest).prefix(FleetStatus.queuedJobsLimit))
        // A pin no image can serve starts nothing, so it must not make its runtime the priority either.
        var pools: [RuntimeID] = []
        // Nor does a job with a size of its own, which goes first by itself.
        for entry in pinned where entry.unservable == nil && entry.resources == nil {
            if let pool = entry.pool.flatMap(RuntimeID.init(rawValue:)), !pools.contains(pool) { pools.append(pool) }
        }
        return pools
    }

    /// The Tart image each servable pinned job needs, in pin order: "" for the base image (the key the scale plan
    /// uses), else the named or derived image. Feeds `ScalePlan.Input.priorityImages`. Call after `applyPins`.
    func pinnedImages(of queue: QueueSnapshot, baseImage: String) -> [String] {
        let pins = queuePins.withLock { $0 }
        let byID = Dictionary(
            queue.all.compactMap { entry in entry.id.map { ($0, entry) } }, uniquingKeysWith: { first, _ in first })
        var images: [String] = []
        for id in pins {
            guard let entry = byID[id], entry.pool == RuntimeID.tart.rawValue, entry.unservable == nil,
                entry.resources == nil, let image = entry.image
            else { continue }
            let key = image == baseImage ? "" : image
            if !images.contains(key) { images.append(key) }
        }
        return images
    }

    /// Why a waiting pinned job routed to Tart cannot run on any configured image, or nil. Only pinned Tart jobs are
    /// checked: an unpinned job keeps counting as base-image demand, as it always has.
    static func pinnedUnservableReason(
        _ job: ForgeJob, account: String, routerState: Router.Snapshot, pinned: Set<String>
    ) -> String? {
        guard !job.isAssigned, pinned.contains(job.queueKey(account: account)),
            routerState.model.runtime(for: job) == .tart
        else { return nil }
        // The base image's runners register with its `image_labels` too (the synthesized entry named after
        // `image:`), so a job asking for only some of them runs there, as it does unpinned.
        let base = routerState.images.first { $0.name == routerState.baseImage }?.advertisedLabels ?? []
        return ImageRouting.unservableReason(
            labels: job.labels, images: routerState.images,
            poolLabels: (routerState.model.pools[.tart]?.labels ?? []) + base)
    }

    /// The jobs that count toward this pass's demand: all but the pinned ones no image can run, which start no VM, and
    /// those with a size of their own, which are planned one by one.
    static func countedJobs(
        _ jobs: [ForgeJob], account: String, routerState: Router.Snapshot, pinned: Set<String>
    ) -> [ForgeJob] {
        jobs.filter {
            $0.resources == nil
                && pinnedUnservableReason($0, account: account, routerState: routerState, pinned: pinned) == nil
        }
    }
}

extension ForgeJob {
    /// A key for this job that holds across polls: the forge's own job id when it exposes one, else the account,
    /// repository, name and the labels it asks for. Two identical jobs of one repository then share a pin, which is
    /// harmless. The labels keep apart scale-set placeholders that have no job id and share a name and repository
    /// but ask for different images, so a pin cannot map one of them to the other's image.
    func queueKey(account: String) -> String {
        if let jobID = correlation?.jobID { return "\(account)#\(jobID)" }
        var asked = labels ?? []
        if case .valid(let size) = resources { asked += size.labels }
        let labelPart = asked.sorted().joined(separator: ",")
        return "\(account)/\(repository ?? "-")/\(name)" + (labelPart.isEmpty ? "" : "[\(labelPart)]")
    }
}
