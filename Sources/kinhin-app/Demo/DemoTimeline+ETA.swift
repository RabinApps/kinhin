#if DEBUG
    import Foundation
    import KinhinKit

    extension DemoTimeline {
        /// The ETA store at `elapsed` seconds into the script: empty, then building samples, then an estimate that
        /// matches the queue, job slots and running jobs the Fleet page shows at that moment.
        func eta(elapsed: Double) -> ETAStatus {
            let samples = elapsed < 6 ? 0 : elapsed < 16 ? 12 : 24
            let minSamples = 20
            let runs = jobs.map(\.run).sorted()
            guard samples >= minSamples, !runs.isEmpty else {
                return ETAStatus(
                    enabled: true, storeBuilt: samples > 0, queueClear: nil, samples: samples, minSamples: minSamples,
                    lookbackDays: 30)
            }
            let mean = runs.reduce(0, +) / Double(runs.count)
            let median = (runs[(runs.count - 1) / 2] + runs[runs.count / 2]) / 2
            let placed = placements(at: elapsed)
            let running = placed.compactMap { placement in
                placement.progress.map { (vm: placement.vmID, left: placement.job.run * (1 - $0)) }
            }
            let depth = placed.filter { $0.stage == .queued }.count
            // Each queued job takes the slot that frees up first, as the engine's estimate does.
            var slots = running.map(\.left) + Array(repeating: 0, count: max(0, capacity - running.count))
            for _ in 0..<depth {
                guard let next = slots.indices.min(by: { slots[$0] < slots[$1] }) else { break }
                slots[next] += mean
            }
            return ETAStatus(
                enabled: true, storeBuilt: true,
                queueClear: QueueClearETA(
                    samples: samples, typicalDurationSeconds: mean, medianDurationSeconds: median, queueDepth: depth,
                    effectiveJobCapacity: capacity, estimatedClearSeconds: depth == 0 ? nil : slots.max(),
                    confidence: .high),
                samples: samples, minSamples: minSamples, lookbackDays: 30,
                runningJobEstimates: running.map {
                    RunningJobETA(vm: $0.vm, runner: $0.vm, estimatedRemainingSeconds: $0.left)
                })
        }
    }
#endif
