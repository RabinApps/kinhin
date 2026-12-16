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
        return ETAStatus(enabled: enabled, storeBuilt: built, queueClear: estimate)
    }

    /// Clear the store's history. Mutating.
    public func etaClear() {
        etaStore.clear()
    }

    /// Rebuild the store's history from finished-job timings the engine has
    /// captured. Today this walks the engine's job traces plus any provider
    /// outcomes it recorded; the ingest layer (a follow-up) grows this into a
    /// richer history from forge reads. Mutating.
    public func etaRebuild() {
        let records = rebuildRecords()
        etaStore.rebuild(from: records)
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

    /// Finished-job records the engine can rebuild the store from today: the
    /// job traces that finished while this engine ran, plus any provider
    /// outcomes it attached. This is a first cut — a follow-up ingest layer
    /// (reading finished jobs from the forges' histories) grows the store far
    /// beyond what the engine sees live.
    private func rebuildRecords() -> [TimingRecord] {
        guard config.eta.enabled else { return [] }
        let traces = jobTraces.withLock { $0 }
        var records: [TimingRecord] = []
        for (id, trace) in traces {
            // The VM record tells us the runtime that executed the job.
            guard let record = store.all.first(where: { $0.id == id }) else { continue }
            let runtime = record.runtime ?? RuntimeID.tart.rawValue
            // No provider outcome is stored on the trace today; the rebuild
            // uses the correlation times the forge attached.
            let outcome: JobOutcome? = nil
            let rec = TimingIngest.record(for: trace, outcome: outcome, vmRuntime: runtime)
            if rec.durationSeconds != nil { records.append(rec) }
        }
        return records
    }
}
