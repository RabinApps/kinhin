import Foundation

// How many jobs one instance takes. One figure for the whole plan, except where `strict` keeps an instance to one runner
// (`SingleRunnerTargets`).
extension ScalePlan.Input {
    /// The jobs one instance of `runtime` (and, for Tart, of `image`; nil or "" = the base image) takes at once.
    func jobsPerInstance(_ runtime: RuntimeID, image: String? = nil) -> Int {
        singleRunner.contains(runtime: runtime, image: image) ? 1 : max(1, runnersPerVM)
    }

    func jobsPerInstance(_ key: ScalePlan.IdleKey) -> Int { jobsPerInstance(key.runtime, image: key.image) }
}

extension ScalePlan {
    /// Instances that should exist for the queue, within the fleet's bounds.
    static func desiredCount(_ input: Input) -> Int {
        guard !input.singleRunner.isEmpty, input.runnersPerVM > 1 else {
            return Autoscaler.desiredCount(
                queueDepth: input.demand.values.reduce(0) { $0 + $1.values.reduce(0, +) },
                minRunners: input.minRunners, maxRunners: input.maxRunners, capacityCap: input.capacityCap,
                runnersPerVM: max(1, input.runnersPerVM))
        }
        // Runtimes and images differ in what an instance takes, so each needs its own instances.
        var keys = Set(input.demand.values.flatMap(\.keys)).map { IdleKey(runtime: $0) }
        if keys.contains(where: { $0.runtime == .tart }) {
            keys += input.imageDemand.keys.filter { !$0.isEmpty }.map { IdleKey(runtime: .tart, image: $0) }
        }
        return Autoscaler.desiredCount(
            queueDepth: keys.reduce(0) { $0 + queuedNeed($1, input: input) }, minRunners: input.minRunners,
            maxRunners: input.maxRunners, capacityCap: input.capacityCap)
    }
}
