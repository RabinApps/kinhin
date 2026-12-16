import Foundation
import Synchronization

// MARK: - ETA surface on FleetEngine

extension FleetEngine {
    /// The daemon's `eta_status` answer: whether the store is enabled, whether
    /// it has been built, and the queue-clear ETA estimate.
    public func etaStatus() async throws -> ETAStatus {
        let store = etaStore
        let enabled = store.enabled
        let built = store.isBuilt
        // Queue-clear estimate uses the current queue and the current effective
        // job capacity, plus the store's finished-job timings.
        let (depth, capacity, samples) = await queueClearInputs()
        let estimate: QueueClearETA?
        if samples >= store.config.minSamples {
            let typical = store.typicalDuration()
            let median = store.typicalDuration()?.median
            let clear = estimateClear(queueDepth: depth, capacity: capacity, typicalSeconds: typical?.mean)
            estimate = QueueClearETA(
                samples: samples,
                typicalDurationSeconds: typical?.mean,
                medianDurationSeconds: median,
                queueDepth: depth,
                effectiveJobCapacity: capacity,
                estimatedClearSeconds: clear
            )
        } else {
            estimate = nil
        }
        return ETAStatus(
            enabled: enabled, storeBuilt: built, queueClear: estimate, samples: samples,
            minSamples: store.config.minSamples, lookbackDays: store.config.lookbackDays)
    }

    /// Clear the store's history. Mutating.
    public func etaClear() {
        etaStore.clear()
    }

    /// Rebuild the store's history from finished-job timings the engine has
    /// captured this run. Leaves the stored history untouched and returns false
    /// when the engine has captured nothing (for example, right after a
    /// restart). Mutating.
    @discardableResult
    public func etaRebuild() -> Bool {
        let records = rebuildRecords()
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

    // MARK: - Queue-clear inputs

    /// Current queue depth, effective job capacity, and the finished-job sample
    /// count, all from the current engine state plus the store.
    private func queueClearInputs() async -> (depth: Int, capacity: Int, samples: Int) {
        let status = await statusBox.get()
        let depth = status.queueDepth
        // Effective job capacity: the fleet's current job-capacity ceiling,
        // which is the min of the desired instance cap, the configured max and
        // the per-runtime caps, times runners_per_vm.
        let capacity = effectiveJobCapacity()
        let samples = etaStore.sampleCount()
        return (depth, capacity, samples)
    }

    /// Effective finished-job capacity: concurrent jobs the fleet can run right
    /// now. Mirrors the capacity report's `jobCapacity`.
    private func effectiveJobCapacity() -> Int {
        let caps = capacity
        let maxInstances = min(caps.maxConcurrent, config.maxRunners)
        return maxInstances * max(1, config.runnersPerVM)
    }

    /// Estimate the seconds to clear the current queue at the current capacity,
    /// from the store's mean finished-job duration.
    /// - Parameters:
    ///   - queueDepth: current queued jobs.
    ///   - capacity: concurrent job slots available.
    ///   - typicalSeconds: mean finished-job duration from the store.
    /// - Returns: nil when typicalSeconds is nil or when there is no queue; the
    ///   estimate otherwise.
    private func estimateClear(queueDepth: Int, capacity: Int, typicalSeconds: Double?) -> Double? {
        guard queueDepth > 0, let typical = typicalSeconds, typical > 0, capacity > 0 else { return nil }
        // Throughput: how many jobs finish per second across the fleet.
        let throughput = Double(capacity) / typical
        // Wall-clock seconds to drain the queue at that throughput.
        return Double(queueDepth) / throughput
    }

    // MARK: - Rebuild records

    /// Finished-job records captured while this engine ran, kept up to
    /// `eta.max_samples` by `recordFinishedJobTiming`.
    private func rebuildRecords() -> [TimingRecord] {
        guard config.eta.enabled else { return [] }
        return finishedTimings.withLock { $0 }
    }
}
