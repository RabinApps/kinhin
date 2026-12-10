import Foundation

// MARK: - Job usage

/// CPU and memory samples of one job's instance, taken every few seconds
/// while its runner runs, summarized as Relay's `JobUsage`: the 95th
/// percentile and the peak, so a short spike sets the peak but not the p95.
struct RelayUsageSamples: Sendable, Equatable {
    /// The cores and memory the job could use (its instance's shape).
    let cpus: Int
    let memoryMB: Int
    private(set) var cpuShares: [Double] = []
    private(set) var memoryMBs: [Int] = []

    init(cpus: Int, memoryMB: Int) {
        self.cpus = max(1, cpus)
        self.memoryMB = max(1, memoryMB)
    }

    /// Adds one sample as `UsageSampler` reports it. `cpuPercent` is a percent
    /// of one core for containers (250 = 2.5 cores) and a percent of the VM's
    /// own cores for Tart (`perInstanceCores`), so both become a 0–1 share here.
    mutating func add(_ usage: ResourceUsage, perInstanceCores: Bool) {
        if let percent = usage.cpuPercent, percent.isFinite, percent >= 0 {
            let share = perInstanceCores ? percent / 100 : percent / 100 / Double(cpus)
            cpuShares.append(min(1, share))
        }
        if let memory = usage.memoryUsedMB, memory >= 0 { memoryMBs.append(memory) }
    }

    /// The summary, or nil before the first sample (a job too short to sample sends none).
    var usage: RelayJobUsage? {
        guard !cpuShares.isEmpty || !memoryMBs.isEmpty else { return nil }
        return RelayJobUsage(
            cpuP95: Self.p95(cpuShares) ?? 0, cpuPeak: cpuShares.max() ?? 0,
            memoryP95Mb: Self.p95(memoryMBs.map(Double.init)).map { Int($0.rounded()) } ?? 0,
            memoryPeakMb: memoryMBs.max() ?? 0, cpus: cpus, memoryMb: memoryMB,
            samples: max(cpuShares.count, memoryMBs.count))
    }

    /// Nearest-rank 95th percentile: 95% of samples are at or under it.
    static func p95(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let rank = Int((0.95 * Double(sorted.count)).rounded(.up))
        return sorted[max(0, min(sorted.count - 1, rank - 1))]
    }
}
