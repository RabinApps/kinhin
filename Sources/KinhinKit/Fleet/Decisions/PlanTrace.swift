import Foundation

/// A scaling decision and everything it was made from (`DecisionRecorder.plan`).
struct PlanTrace: Encodable {
    var input: Input
    var plan: Plan

    struct Size: Encodable {
        var cpu: Int
        var memoryGB: Int

        init(_ budget: RuntimeCapacity.Budget) {
            cpu = budget.cpu
            memoryGB = budget.memoryGB
        }
    }

    /// Something of one runtime, Tart image or container pool.
    struct Member<Value: Encodable>: Encodable {
        var runtime: String
        var image: String?
        var pool: String?
        var value: Value

        static func list(_ values: [ScalePlan.IdleKey: Value]) -> [Self]? {
            guard !values.isEmpty else { return nil }
            return values.sorted { $0.key < $1.key }.map { key, value in
                Self(
                    runtime: key.runtime.rawValue, image: key.image.isEmpty ? nil : key.image,
                    pool: key.pool.isEmpty ? nil : key.pool, value: value)
            }
        }
    }

    struct SingleRunner: Encodable {
        var runtimes: [String]
        var images: [String]
        var macOSImages: [String]?
    }

    struct ContainerPool: Encodable {
        var cpus: Int
        var memoryGB: Int
        var max: Int?
    }

    struct Borrow: Encodable {
        var usable: Size
        var shapes: [String: Size]
        /// Nil: no limit.
        var dockerMaxSlots: Int?
    }

    struct Outside: Encodable {
        var refusedImages: [String: [String]]
        var inContainers: Bool
        var onDocker: Bool
    }

    /// A queued job that asks for its own CPUs and memory.
    struct SizedJob: Encodable {
        var account: String
        var runtime: String
        var image: String?
        var pool: String?
        var request: JobResources
        var size: Size
        var enqueuedAt: Date?
        var pin: Int?

        init(_ job: ScalePlan.SizedJob) {
            account = job.account
            runtime = job.runtime.rawValue
            image = job.image
            pool = job.pool
            request = job.request
            size = .init(job.size)
            enqueuedAt = job.enqueuedAt
            pin = job.pin
        }
    }

    struct Input: Encodable {
        var now: Date
        var records: [VMRecord]?
        var demand: [String: [String: Int]]?
        var includesRunning: [String]?
        var attached: [String]
        var failedAccounts: [String]?
        var queueDates: [String: [String: [Date]]]?
        var accountContainerPools: [String: [String: Int]]?
        var accountImages: [String: [String: Int]]?
        var accountDates: [String: [Member<[Date]>]]?
        var runnersPerVM: Int
        var singleRunner: SingleRunner?
        var minRunners: Int
        var maxRunners: Int
        var capacity: Int
        var runtimeCaps: [String: Int]?
        var heldRuntimes: [String]?
        var runtimes: [String]
        var defaultRuntime: String
        var warmPool: [String: Int]?
        var warmMaxAge: TimeInterval
        var warmShape: Size?
        var shapes: [String: Size]?
        var imageDemand: [String: Int]?
        var minIdle: [Member<Int>]?
        var containerPoolDemand: [String: Int]?
        var containerPools: [String: ContainerPool]?
        var defaultContainerPool: String?
        var containerBudget: Size?
        var unavailableContainerPools: [String]?
        var borrow: Borrow?
        var outside: Outside?
        var pinnedRuntimes: [String]?
        var pinnedImages: [String]?
        var sizedJobs: [SizedJob]?
        var jobBudgets: [String: Size]?
        var jobShares: [String: Size]?
        var dockerMaxSlots: Int?
    }

    struct Plan: Encodable {
        var desired: Int
        var target: Int
        var active: Int
        var unmet: [String: Int]?
        var slots: [SlotTrace]?
        var scaleDown: [String]?
        var scaleDownHeld: Bool?
        var evict: [String]?
        var warmSpawn: [String: Int]?

        init(_ plan: ScalePlan) {
            desired = plan.desired
            target = plan.target
            active = plan.active
            unmet = named(plan.unmetByPool)
            slots = present(plan.slots.map(SlotTrace.init))
            scaleDown = present(plan.scaleDown)
            scaleDownHeld = plan.scaleDownHeld ? true : nil
            // Swift takes the ones in the way from a set, so their order differs from run to run.
            evict = present(plan.evict.sorted())
            warmSpawn = present(plan.warmSpawn)
        }
    }

    /// `record` without what no decision reads: addresses, errors and the jobs that run on it.
    static func scrubbed(_ record: VMRecord) -> VMRecord {
        var record = record
        record.runnerName = nil
        record.ip = nil
        record.job = nil
        record.repos = nil
        record.runningJobs = nil
        record.unattributedReason = nil
        record.usage = nil
        record.error = nil
        return record
    }
}

extension PlanTrace.Input {
    init(_ input: ScalePlan.Input) {
        now = input.now
        records = present(input.records.map(PlanTrace.scrubbed))
        demand = present(input.demand.mapValues { named($0) ?? [:] })
        includesRunning = present(input.includesRunning.sorted())
        attached = input.attached.sorted()
        failedAccounts = present(input.failedForges.sorted())
        queueDates = present(input.queueDatesByAccount.mapValues { named($0) ?? [:] })
        accountContainerPools = present(input.perAccount.containerPools)
        accountImages = present(input.perAccount.images)
        accountDates = present(input.perAccount.dates.mapValues { PlanTrace.Member.list($0) ?? [] })
        runnersPerVM = input.runnersPerVM
        singleRunner =
            input.singleRunner == SingleRunnerTargets()
            ? nil
            : .init(
                runtimes: input.singleRunner.runtimes.map(\.rawValue).sorted(),
                images: input.singleRunner.images.sorted(), macOSImages: input.singleRunner.macOSImages?.sorted())
        minRunners = input.minRunners
        maxRunners = input.maxRunners
        capacity = input.capacityCap
        runtimeCaps = named(input.poolCaps)
        heldRuntimes = present(input.heldRuntimes.map(\.rawValue).sorted())
        runtimes = input.existingPools.map(\.rawValue).sorted()
        defaultRuntime = input.defaultRuntime.rawValue
        warmPool = present(input.warmPool)
        warmMaxAge = input.warmMaxAge
        warmShape = input.warmShape.map(PlanTrace.Size.init)
        shapes = named(input.shapes)?.mapValues(PlanTrace.Size.init)
        imageDemand = present(input.imageDemand)
        minIdle = PlanTrace.Member.list(input.minIdle)
        containerPoolDemand = present(input.containerPoolDemand)
        containerPools = present(
            input.containerPools.mapValues { .init(cpus: $0.cpus, memoryGB: $0.memoryGB, max: $0.max) })
        defaultContainerPool = input.defaultContainerPool.isEmpty ? nil : input.defaultContainerPool
        containerBudget = input.containerBudget.map(PlanTrace.Size.init)
        unavailableContainerPools = present(input.unavailableContainerPools.sorted())
        borrow = input.borrow.map {
            .init(
                usable: .init($0.usable), shapes: named($0.shapes)?.mapValues(PlanTrace.Size.init) ?? [:],
                dockerMaxSlots: $0.dockerMaxSlots == .max ? nil : $0.dockerMaxSlots)
        }
        // Without such an account the two flags decide nothing.
        outside =
            input.outsideRunners.isEmpty
            ? nil
            : .init(
                refusedImages: input.outsideRunners.mapValues { $0.sorted() },
                inContainers: input.outsideRunnersInContainers, onDocker: input.outsideRunnersOnDocker)
        pinnedRuntimes = present(input.priorityPools.map(\.rawValue))
        pinnedImages = present(input.priorityImages)
        sizedJobs = present(input.sizedJobs.map(PlanTrace.SizedJob.init))
        // They only count for jobs with a size.
        guard sizedJobs != nil else { return }
        jobBudgets = named(input.jobBudgets)?.mapValues(PlanTrace.Size.init)
        jobShares = named(input.jobShares)?.mapValues(PlanTrace.Size.init)
        dockerMaxSlots = input.dockerMaxSlots
    }
}

/// `values`, or nil when there are none, so that the line leaves them out.
private func present<Values: Collection>(_ values: Values) -> Values? { values.isEmpty ? nil : values }

/// `values` by the name of their runtime, or nil when there are none.
private func named<Value>(_ values: [RuntimeID: Value]) -> [String: Value]? {
    present(Dictionary(uniqueKeysWithValues: values.map { ($0.key.rawValue, $0.value) }))
}
