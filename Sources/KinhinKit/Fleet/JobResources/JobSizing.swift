import Foundation

/// What a job may ask for on each runtime, and the size its request comes to (`job_resources:`).
struct JobSizing: Sendable, Equatable {
    /// The CPU and memory instances of a runtime may use together: its share of the host, or the whole host for one
    /// that borrows idle room. A runtime without an entry gives its jobs no size of their own.
    var budgets: [RuntimeID: RuntimeCapacity.Budget]
    /// The part of that which is the runtime's own.
    var shares: [RuntimeID: RuntimeCapacity.Budget]
    var maxCPUs: Int?
    var maxMemoryGB: Int?

    /// Nil while `job_resources:` is off.
    static func make(config: KinhinConfig, host: HostResources) -> JobSizing? {
        guard config.jobResources.enabled else { return nil }
        return JobSizing(
            budgets: RuntimeCapacity.budgets(for: config, host: host, borrowed: true),
            shares: RuntimeCapacity.budgets(for: config, host: host, borrowed: false),
            maxCPUs: config.jobResources.maxCPUs, maxMemoryGB: config.jobResources.maxMemoryGB)
    }

    /// The size labels runners may register with, which the forges are asked about.
    var servedLabels: [String] {
        JobResources.servedLabels(
            maxCPUs: min(budgets.values.map(\.cpu).max() ?? 0, maxCPUs ?? .max),
            maxMemoryGB: min(budgets.values.map(\.memoryGB).max() ?? 0, maxMemoryGB ?? .max))
    }

    /// Where a request landed.
    struct Target: Sendable, Equatable {
        var runtime: RuntimeID
        /// What an instance there has without a request.
        var configured: RuntimeCapacity.Budget
        var isMacOS = false
    }

    enum Outcome: Equatable {
        case size(RuntimeCapacity.Budget)
        /// Why no instance can be started for the request, now or later.
        case refused(String)
    }

    /// The size of an instance for `request` on `target`: what was asked, else what is configured.
    func outcome(of request: JobResources.Request, on target: Target) -> Outcome {
        let asked: JobResources
        switch request {
        case .invalid(let reason): return .refused(reason)
        case .valid(let resources): asked = resources
        }
        guard let budget = budgets[target.runtime] else {
            return .refused("jobs on \(target.runtime.rawValue) cannot choose their CPUs and memory")
        }
        let least = Self.least(on: target)
        if let cpus = asked.cpus {
            if cpus < least.cpu { return .refused("\(cpus) CPUs are too few: a macOS VM needs \(least.cpu)") }
            if let maxCPUs, cpus > maxCPUs {
                return .refused("it asks for \(cpus) CPUs, more than job_resources.max_cpus (\(maxCPUs))")
            }
            if cpus > budget.cpu {
                return .refused("it asks for \(cpus) CPUs, but \(target.runtime.rawValue) may use \(budget.cpu) here")
            }
        }
        if let memoryGB = asked.memoryGB {
            if memoryGB < least.memoryGB {
                let guest = target.isMacOS ? "a macOS VM" : "a runner on \(target.runtime.rawValue)"
                return .refused("\(memoryGB) GB of memory is too little: \(guest) needs \(least.memoryGB)")
            }
            if let maxMemoryGB, memoryGB > maxMemoryGB {
                return .refused(
                    "it asks for \(memoryGB) GB of memory, more than job_resources.max_memory_gb (\(maxMemoryGB))")
            }
            if memoryGB > budget.memoryGB {
                return .refused(
                    "it asks for \(memoryGB) GB of memory, but \(target.runtime.rawValue) may use "
                        + "\(budget.memoryGB) GB here")
            }
        }
        // The configured half never makes a request too big for the host.
        return .size(
            .init(
                cpu: asked.cpus ?? min(target.configured.cpu, budget.cpu),
                memoryGB: asked.memoryGB ?? min(target.configured.memoryGB, budget.memoryGB)))
    }

    /// The least a guest starts with. macOS needs 4 CPUs and 4 GB, unless the config already runs it with less.
    private static func least(on target: Target) -> RuntimeCapacity.Budget {
        if target.isMacOS {
            return .init(cpu: min(4, target.configured.cpu), memoryGB: min(4, target.configured.memoryGB))
        }
        return .init(cpu: 1, memoryGB: target.runtime == .docker ? 1 : 2)
    }
}

extension RuntimeCapacity {
    /// The CPU and memory each runtime's instances may use together, with what `borrow_idle` lends them if `borrowed`.
    /// The host itself has no such limit to give.
    static func budgets(for config: KinhinConfig, host: HostResources, borrowed: Bool) -> [RuntimeID: Budget] {
        let usable = Budget(
            cpu: max(0, host.logicalCores - config.reserve.cpu),
            memoryGB: max(0, host.memoryGB - config.reserve.memoryGB))
        guard isPartitioned(config), let routing = config.runtimes else {
            return [Capacity.primaryRuntime(of: config): usable]
        }
        var budgets = shares(
            hostUsableCPU: usable.cpu, hostUsableMemoryGB: usable.memoryGB,
            weights: enabledWeights(routing.budget, in: config), defaultRuntime: routing.defaultRuntime)
        budgets[.host] = nil
        if borrowed, routing.borrowIdle {
            for runtime in ScalePlan.borrowers where budgets[runtime] != nil { budgets[runtime] = usable }
        }
        return budgets
    }
}
