import Foundation
import Synchronization

// MARK: - ETA surface on FleetEngine

extension FleetEngine {
    /// Whether jobs are followed from pickup to verdict: for telemetry, or for the ETA store, which works on its own.
    var tracksJobs: Bool { telemetry.isEnabled || etaStore.enabled }

    /// The daemon's `eta_status` answer: whether the store is enabled, whether
    /// it has been built, and the queue-clear ETA estimate.
    public func etaStatus() async throws -> ETAStatus {
        let store = etaStore
        let enabled = store.enabled
        let built = store.isBuilt
        let samples = store.samples()
        let estimate: QueueClearETA?
        let runningEstimates: [RunningJobETA]?
        if samples.count >= store.config.minSamples, let overall = Self.meanAndMedian(samples.map(\.durationSeconds)) {
            let data = await queueClearData(samples: samples, overall: overall)
            let unknownRuntimes = samples.filter { RuntimeID(rawValue: $0.runtime) == nil }.count
            let confidence = ETAConfidence.compute(
                durations: samples.map(\.durationSeconds),
                latestSampleAt: samples.map(\.capturedAt).max(),
                lookbackDays: store.config.lookbackDays,
                unknownRuntimeSamples: unknownRuntimes,
                fallbackRuntimes: data.fallbackRuntimes
            )
            estimate = QueueClearETA(
                samples: samples.count,
                typicalDurationSeconds: overall.mean,
                medianDurationSeconds: overall.median,
                queueDepth: data.depth,
                effectiveJobCapacity: data.capacity,
                estimatedClearSeconds: data.seconds,
                confidence: confidence,
                jobEstimates: data.jobEstimates
            )
            runningEstimates = data.runningJobEstimates
        } else {
            estimate = nil
            runningEstimates = nil
        }
        return ETAStatus(
            enabled: enabled, storeBuilt: built, queueClear: estimate, samples: samples.count,
            minSamples: store.config.minSamples, lookbackDays: store.config.lookbackDays,
            runningJobEstimates: runningEstimates)
    }

    /// Clear the store's history. Mutating.
    public func etaClear() {
        etaStore.clear()
    }

    /// Rebuild the store's history from the persisted history, the timings
    /// the engine has captured this run, and the attached forges' recent
    /// finished-job durations (when a forge can list them). Duplicate jobs are
    /// kept once, preferring the persisted or captured record because it
    /// carries the job's runtime. Leaves the stored history untouched and
    /// returns false when no source has a record. Mutating.
    @discardableResult
    public func etaRebuild() async -> Bool {
        guard etaStore.enabled else { return false }
        let captured = finishedTimings.withLock { $0 }
        let persisted = etaStore.allRecords()
        let forged = await forgeFinishedTimings()
        let records = Self.mergedHistory(persisted: persisted, captured: captured, forged: forged)
        guard !records.isEmpty else { return false }
        etaStore.rebuild(from: records)
        return true
    }

    // MARK: - Ingest

    /// Record one finished job's timings in the ETA store and the engine's
    /// rebuild buffer. Runs even when telemetry is off, so `eta:` works on its
    /// own.
    func recordFinishedJobTiming(id: String, trace: JobTrace, outcome: JobOutcome?, observedSeconds: Double?) {
        guard etaStore.enabled else { return }
        let record = TimingIngest.record(
            for: trace, outcome: outcome, vmRuntime: recordedRuntime(of: id).rawValue,
            observedDurationSeconds: observedSeconds)
        etaStore.write(record)
        finishedTimings.withLock { timings in
            timings.append(record)
            let limit = max(1, etaStore.config.maxSamples)
            if timings.count > limit {
                timings.removeFirst(timings.count - limit)
            }
        }
    }

    // MARK: - Queue-clear estimate

    /// The queue depth, fleet job capacity, estimated seconds to clear the
    /// queue, and the queued runtimes that fell back to the overall mean. The
    /// estimate accounts for jobs already running and uses each runtime's own
    /// samples (when it has enough) and job slots.
    private func queueClearData(
        samples: [TimingSample], overall: (mean: Double, median: Double)
    ) async -> QueueClearData {
        let status = await statusBox.get()
        let depth = status.queueDepth
        let capacity = effectiveJobCapacity()

        // Runtime-specific means use the runtime's own samples when it has at
        // least `min_samples`; otherwise fall back to the overall mean.
        let runtimeMeans = Self.runtimeMeans(from: samples, minSamples: etaStore.config.minSamples)

        let queued = queuedCounts(status: status, depth: depth)
        let running = runningRemaining(
            status: status, runtimeMeans: runtimeMeans, overallMean: overall.mean, now: Date())
        let jobEstimates = queuedJobEstimates(
            status: status, depth: depth, runtimeMeans: runtimeMeans, overallMean: overall.mean,
            capacity: capacity, running: running)
        guard depth > 0 else {
            return QueueClearData(
                depth: depth, capacity: capacity, seconds: nil, fallbackRuntimes: [],
                jobEstimates: [], runningJobEstimates: running.estimates)
        }

        var fallbackRuntimes: Set<String> = []
        for runtime in queued.byRuntime.keys where runtimeMeans[runtime.rawValue] == nil {
            fallbackRuntimes.insert(runtime.rawValue)
        }
        if queued.unknown > 0 { fallbackRuntimes.insert("unknown") }
        var estimates: [Double] = []
        var missingCapacity = false
        for (runtime, count) in queued.byRuntime {
            let mean = runtimeMeans[runtime.rawValue] ?? overall.mean
            let slots = runtimeJobCapacity(runtime)
            guard slots > 0 else {
                missingCapacity = true
                continue
            }
            let remaining = running.byRuntime[runtime] ?? []
            if let finish = Self.makespan(count: count, mean: mean, slots: slots, running: remaining) {
                estimates.append(finish)
            }
        }
        if queued.unknown > 0 {
            guard capacity > 0 else {
                return QueueClearData(
                    depth: depth, capacity: capacity, seconds: nil, fallbackRuntimes: fallbackRuntimes,
                    jobEstimates: jobEstimates, runningJobEstimates: running.estimates)
            }
            if let finish = Self.makespan(
                count: queued.unknown, mean: overall.mean, slots: capacity, running: running.all)
            {
                estimates.append(finish)
            }
        }
        guard !missingCapacity else {
            return QueueClearData(
                depth: depth, capacity: capacity, seconds: nil, fallbackRuntimes: fallbackRuntimes,
                jobEstimates: jobEstimates, runningJobEstimates: running.estimates)
        }
        return QueueClearData(
            depth: depth, capacity: capacity, seconds: estimates.max(), fallbackRuntimes: fallbackRuntimes,
            jobEstimates: jobEstimates, runningJobEstimates: running.estimates)
    }

    /// Per-job finish estimates for the queued entries that carry an id: each
    /// job takes the next free job slot for its runtime, starting after any
    /// running job in that slot and after earlier queued jobs in that slot.
    private func queuedJobEstimates(
        status: FleetStatus, depth: Int, runtimeMeans: [String: Double], overallMean: Double,
        capacity: Int, running: (byRuntime: [RuntimeID: [Double]], all: [Double], estimates: [RunningJobETA])
    ) -> [QueueJobETA] {
        let listed = Array((status.queuedJobs ?? []).prefix(depth))
        guard !listed.isEmpty else { return [] }
        var availability: [String: [Double]] = [:]
        var out: [QueueJobETA] = []
        for entry in listed {
            let runtime = entry.pool.flatMap(RuntimeID.init(rawValue:))
            let key = runtime?.rawValue ?? ""
            let mean: Double
            let slots: Int
            let remaining: [Double]
            if let runtime {
                mean = runtimeMeans[runtime.rawValue] ?? overallMean
                slots = runtimeJobCapacity(runtime)
                remaining = running.byRuntime[runtime] ?? []
            } else {
                mean = overallMean
                slots = capacity
                remaining = running.all
            }
            guard slots > 0 else { continue }
            var free = availability[key] ?? Self.slotAvailability(running: remaining, slots: slots)
            guard let slot = free.indices.min(by: { free[$0] < free[$1] }) else { continue }
            let finish = free[slot] + mean
            free[slot] = finish
            availability[key] = free
            if let id = entry.id {
                out.append(QueueJobETA(id: id, estimatedFinishSeconds: finish))
            }
        }
        return out
    }

    /// When each job slot frees up: running jobs occupy slots first, and free
    /// slots start at zero.
    private static func slotAvailability(running: [Double], slots: Int) -> [Double] {
        var free = Array(repeating: 0.0, count: max(1, slots))
        for (index, remaining) in running.enumerated() {
            free[index % free.count] += max(0, remaining)
        }
        return free
    }

    /// The finish time of the last job when `count` jobs of `mean` duration
    /// run on `slots` parallel job slots, starting after any running jobs.
    private static func makespan(count: Int, mean: Double, slots: Int, running: [Double]) -> Double? {
        guard count > 0, slots > 0 else { return nil }
        var free = slotAvailability(running: running, slots: slots)
        for _ in 0..<count {
            guard let slot = free.indices.min(by: { free[$0] < free[$1] }) else { return nil }
            free[slot] += mean
        }
        return free.max()
    }

    /// Queued jobs per runtime and with an unknown runtime. Uses the head of
    /// the published queue list when it carries runtimes; jobs beyond the
    /// capped list are spread in the same proportions.
    private func queuedCounts(
        status: FleetStatus, depth: Int
    ) -> (byRuntime: [RuntimeID: Int], unknown: Int) {
        let entries = status.queuedJobs ?? []
        guard !entries.isEmpty else { return ([:], depth) }
        let listed = Array(entries.prefix(depth))
        guard !listed.isEmpty else { return ([:], depth) }
        var known: [RuntimeID: Int] = [:]
        var unknown = 0
        for entry in listed {
            if let pool = entry.pool, let runtime = RuntimeID(rawValue: pool) {
                known[runtime, default: 0] += 1
            } else {
                unknown += 1
            }
        }
        let baseTotal = listed.count
        guard baseTotal < depth else { return (known, unknown) }
        // Scale the capped head up to the full queue depth by largest remainder.
        var buckets: [(key: String, count: Int)] = known.map { ($0.key.rawValue, $0.value) }
        if unknown > 0 { buckets.append(("", unknown)) }
        buckets.sort { $0.key < $1.key }
        var scaled: [String: Int] = [:]
        var remainders: [(key: String, remainder: Int)] = []
        var assigned = 0
        for bucket in buckets {
            let product = bucket.count * depth
            let quotient = product / baseTotal
            scaled[bucket.key] = quotient
            assigned += quotient
            remainders.append((bucket.key, product % baseTotal))
        }
        remainders.sort {
            if $0.remainder == $1.remainder { return $0.key < $1.key }
            return $0.remainder > $1.remainder
        }
        var index = 0
        while assigned < depth, !remainders.isEmpty {
            scaled[remainders[index % remainders.count].key, default: 0] += 1
            assigned += 1
            index += 1
        }
        var byRuntime: [RuntimeID: Int] = [:]
        var scaledUnknown = 0
        for (key, count) in scaled {
            if let runtime = RuntimeID(rawValue: key) {
                byRuntime[runtime] = count
            } else {
                scaledUnknown += count
            }
        }
        return (byRuntime, scaledUnknown)
    }

    /// Remaining work, in seconds, of jobs already running: each running job's
    /// runtime mean minus its elapsed time (clamped at zero), or the full mean
    /// when the forge supplied no start time.
    private func runningRemaining(
        status: FleetStatus, runtimeMeans: [String: Double], overallMean: Double, now: Date
    ) -> (byRuntime: [RuntimeID: [Double]], all: [Double], estimates: [RunningJobETA]) {
        var byRuntime: [RuntimeID: [Double]] = [:]
        var all: [Double] = []
        var estimates: [RunningJobETA] = []
        for record in status.records {
            let stamps = FleetStatusFormatter.runningJobs(of: record)
            guard !stamps.isEmpty else { continue }
            let runtime = record.runtimeID ?? .tart
            let mean = runtimeMeans[runtime.rawValue] ?? overallMean
            for stamp in stamps {
                let remaining: Double
                if let started = stamp.startedAt {
                    remaining = max(0, mean - max(0, now.timeIntervalSince(started)))
                } else {
                    remaining = mean
                }
                byRuntime[runtime, default: []].append(remaining)
                all.append(remaining)
                estimates.append(
                    RunningJobETA(vm: record.id, runner: stamp.runner, estimatedRemainingSeconds: remaining))
            }
        }
        return (byRuntime, all, estimates)
    }

    /// Concurrent job slots for one runtime: its share of the instance cap
    /// times `runners_per_vm`.
    private func runtimeJobCapacity(_ runtime: RuntimeID) -> Int {
        router.snapshot.jobCapacity(
            for: runtime, maxRunners: config.maxRunners, capacityCap: capacity.maxConcurrent,
            runnersPerVM: effectiveRunnersPerVM)
    }

    /// Effective finished-job capacity across the fleet's configured pools,
    /// bounded by the global instance cap. Mirrors the capacity report's
    /// `jobCapacity` for single-pool fleets.
    private func effectiveJobCapacity() -> Int {
        let maxInstances = min(capacity.maxConcurrent, config.maxRunners)
        let global = maxInstances * max(1, effectiveRunnersPerVM)
        let pools = router.snapshot.model.pools.keys
        guard !pools.isEmpty else { return global }
        let partitioned = pools.reduce(0) { $0 + runtimeJobCapacity($1) }
        return partitioned > 0 ? min(partitioned, global) : global
    }

    static func meanAndMedian(_ durations: [Double]) -> (mean: Double, median: Double)? {
        guard !durations.isEmpty else { return nil }
        let sorted = durations.sorted()
        let mean = durations.reduce(0, +) / Double(durations.count)
        let middle = sorted.count / 2
        let median =
            sorted.count % 2 == 0 ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
        return (mean, median)
    }

    // MARK: - Rebuild records

    /// Finished jobs the attached forges report within the lookback window.
    /// Forges that cannot list history are skipped, and a forge read error is
    /// logged and skipped so it cannot hide the local history. The runtime is
    /// unknown ("") because the forge does not report which runner ran a past job.
    private func forgeFinishedTimings() async -> [TimingRecord] {
        let limit = max(1, etaStore.config.maxSamples)
        let since = Date().addingTimeInterval(-Double(etaStore.config.lookbackDays * 86400))
        let attached = forgeState.withLock { Array($0.byPlatform.values) }
        var records: [TimingRecord] = []
        for forge in attached {
            do {
                guard let jobs = try await forge.finishedJobs(since: since, limit: limit) else { continue }
                records.append(
                    contentsOf: jobs.map { TimingIngest.record(for: $0, forge: forge.id.rawValue, vmRuntime: "") })
            } catch {
                Log.warn("eta", "could not read finished jobs from \(forge.name): \(error.localizedDescription)")
            }
        }
        return records
    }

    /// Merge history sources in preference order (persisted, captured this
    /// run, forge) and keep one record per job.
    private static func mergedHistory(
        persisted: [TimingRecord], captured: [TimingRecord], forged: [TimingRecord]
    ) -> [TimingRecord] {
        var seen = Set<String>()
        var merged: [TimingRecord] = []
        for record in persisted + captured + forged {
            if let key = identity(of: record.job) {
                guard seen.insert(key).inserted else { continue }
            }
            merged.append(record)
        }
        return merged
    }

    /// Forge + run + job id, or nil when the job has no id to deduplicate on.
    private static func identity(of job: TimingJob) -> String? {
        guard let id = job.id, !id.isEmpty else { return nil }
        return "\(job.forge)|\(job.runID ?? "")|\(id)"
    }
}
