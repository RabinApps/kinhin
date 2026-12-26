import Foundation

// MARK: - Queue and pipeline estimates

extension FleetEngine {
    /// The queue-clear inputs and per-job estimates from one `eta_status` read.
    struct QueueClearData: Sendable {
        let depth: Int
        let capacity: Int
        let seconds: Double?
        let fallbackRuntimes: Set<String>
        let jobEstimates: [QueueJobETA]
        let runningJobEstimates: [RunningJobETA]
    }

    /// Adds per-job and per-step typical durations to a live pipeline from the
    /// ETA store. Jobs and steps already finished keep no estimate.
    func estimatedPipelineDetail(_ detail: PipelineDetail, vmID: String) -> PipelineDetail {
        let samples = etaStore.samples()
        guard samples.count >= etaStore.config.minSamples,
            let overall = Self.meanAndMedian(samples.map(\.durationSeconds))
        else { return detail }

        let runtime = store.all.first(where: { $0.id == vmID })?.runtimeID
        let runtimeMeans = Self.runtimeMeans(from: samples, minSamples: etaStore.config.minSamples)
        let jobMean = runtime.flatMap { runtimeMeans[$0.rawValue] } ?? overall.mean
        let stepSamples = etaStore.stepSamples()
        let stepOverall = Self.stepMeans(stepSamples)
        let stepByRuntime = Self.stepRuntimeMeans(stepSamples)

        let jobs = detail.jobs.map { job in
            let steps = job.steps.map { step in
                let active = step.state == .pending || step.state == .running
                let key = Self.normalizedStepName(step.name)
                let estimate =
                    runtime.flatMap { stepByRuntime[$0.rawValue]?[key] } ?? stepOverall[key]
                return step.estimating(seconds: active ? estimate : step.estimatedDurationSeconds)
            }
            let active = job.state == .pending || job.state == .running
            return job.estimating(
                seconds: active ? jobMean : job.estimatedDurationSeconds, steps: steps)
        }
        return PipelineDetail(
            forge: detail.forge, title: detail.title, repository: detail.repository, ref: detail.ref, sha: detail.sha,
            url: detail.url, state: detail.state, startedAt: detail.startedAt, jobs: jobs,
            granularity: detail.granularity, fetchedAt: detail.fetchedAt)
    }

    private static func normalizedStepName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Mean job duration per runtime, using only runtimes with enough samples.
    static func runtimeMeans(from samples: [TimingSample], minSamples: Int) -> [String: Double] {
        let grouped = Dictionary(grouping: samples, by: \.runtime)
        var means: [String: Double] = [:]
        for (runtime, group) in grouped where group.count >= minSamples {
            if let stats = Self.meanAndMedian(group.map(\.durationSeconds)) {
                means[runtime] = stats.mean
            }
        }
        return means
    }

    private static func stepMeans(_ samples: [StepTimingSample]) -> [String: Double] {
        var grouped: [String: [Double]] = [:]
        for sample in samples {
            let key = normalizedStepName(sample.name)
            guard !key.isEmpty else { continue }
            grouped[key, default: []].append(sample.durationSeconds)
        }
        return grouped.compactMapValues { Self.meanAndMedian($0)?.mean }
    }

    private static func stepRuntimeMeans(_ samples: [StepTimingSample]) -> [String: [String: Double]] {
        var grouped: [String: [String: [Double]]] = [:]
        for sample in samples where !sample.runtime.isEmpty {
            let key = normalizedStepName(sample.name)
            guard !key.isEmpty else { continue }
            grouped[sample.runtime, default: [:]][key, default: []].append(sample.durationSeconds)
        }
        return grouped.mapValues { byName in byName.compactMapValues { Self.meanAndMedian($0)?.mean } }
    }
}

private extension PipelineStep {
    func estimating(seconds: Double?) -> PipelineStep {
        PipelineStep(
            name: name, state: state, startedAt: startedAt, finishedAt: finishedAt, logRef: logRef,
            estimatedDurationSeconds: seconds)
    }
}

private extension PipelineJob {
    func estimating(seconds: Double?, steps: [PipelineStep]) -> PipelineJob {
        PipelineJob(
            id: id, name: name, state: state, startedAt: startedAt, finishedAt: finishedAt, url: url,
            steps: steps, isCurrent: isCurrent, logRef: logRef, runnerName: runnerName,
            estimatedDurationSeconds: seconds)
    }
}
