import Foundation

// The lines of a decision trace (`DecisionRecorder`). A value that is empty, zero or off is left out, so a line shows
// what was special about a pass. `crates/kinhin-plan/tests/decisions` and `crates/kinhin-fleet/tests/engine/decisions.rs`
// read them.

struct QueueTrace: Encodable {
    /// A job as the forge reported it, before `placement:` gives it a target.
    struct Job: Encodable {
        var name: String
        var id: String?
        var repo: String?
        var workflow: String?
        var labels: [String]?
        var enqueuedAt: Date?
        /// The runtime of the scale set it was sent to.
        var hint: String?
        var assigned: Bool?

        init(_ job: ForgeJob) {
            name = LogRedactor.redact(job.name)
            id = job.correlation?.jobID
            repo = job.repository
            workflow = job.correlation?.workflow
            labels = job.sizeLabels.isEmpty ? job.labels : (job.labels ?? []) + job.sizeLabels
            enqueuedAt = job.correlation?.enqueuedAt
            hint = job.runtimeHint?.rawValue
            assigned = job.isAssigned ? true : nil
        }
    }

    struct Account: Encodable {
        var account: String
        var forge: String
        var includesRunning: Bool?
        var orgScope: Bool?
        /// Why the account gets no runner at all.
        var refused: String?
        /// Nil when the queue could not be read.
        var jobs: [Job]?

        init(_ forge: Forge, refused: String?, jobs: [ForgeJob]?) {
            account = forge.account
            self.forge = forge.id.rawValue
            includesRunning = forge.queueIncludesRunning ? true : nil
            orgScope = forge.attributesByRepo ? true : nil
            self.refused = refused
            self.jobs = jobs?.map(Job.init)
        }
    }

    /// Where a waiting job is to run.
    struct Place: Encodable {
        var account: String
        var id: String?
        var runtime: String?
        var image: String?
        /// The named container pool.
        var pool: String?
        /// Why a pinned job fits no image.
        var unservable: String?
        /// Why nothing starts there for its account: `isolation: strict`, or a host runner for many repositories.
        var refused: String?

        init(_ entry: FleetJobsReport.Entry, pool: String?, refused: String?) {
            account = entry.forge
            id = entry.id.map(LogRedactor.redact)
            runtime = entry.pool
            image = entry.image
            self.pool = pool
            unservable = entry.unservable
            self.refused = refused
        }
    }

    var accounts: [Account]
    var pins: [String]?
    /// Every waiting job, in the order of the queue.
    var placed: [Place]
}

struct SlotTrace: Encodable {
    var account: String
    var runtime: String
    var image: String?
    var pool: String?
    var claim: String?
    var idle: Bool?
    /// The size its job asked for.
    var size: ScalePlan.SlotSize?

    init(_ slot: ScalePlan.Slot) {
        account = slot.account
        runtime = slot.runtime.rawValue
        image = slot.image
        pool = slot.pool
        claim = slot.claim
        idle = slot.idle ? true : nil
        size = slot.size
    }
}

struct DiskTrace: Encodable {
    struct Planned: Encodable {
        var slot: SlotTrace
        var instanceGB: Int
    }

    struct Shortage: Encodable {
        var runtime: String
        var availableGB: Int
        var neededGB: Int
    }

    var freeGB: Int
    var reserveGB: Int
    var slots: [Planned]
    var admitted: [SlotTrace]
    var blocked: Shortage?
}

struct StartTrace: Encodable {
    var id: String
    /// Nil for a warm instance, which has no account yet.
    var account: String?
    var runtime: String?
    var image: String?
    var pool: String?
    /// Started for a `min_idle` floor.
    var idle: Bool?
    var isolation: String?
    var runners: Int?
    var softnet: Bool?
    var sandbox: Bool?
    var runnerSudo: Bool?
    var outsideRunner: Bool?
    var cpus: Int?
    var memoryGB: Int?
    var labels: [String]?

    init(_ record: VMRecord, idle: Bool, labels: [String]?) {
        id = record.id
        account = record.platform
        runtime = record.runtime
        image = record.image
        pool = record.pool
        self.idle = idle ? true : nil
        isolation = record.isolation
        runners = record.runners
        softnet = record.softnet
        sandbox = record.sandbox
        runnerSudo = record.runnerSudo
        outsideRunner = record.outsideRunner
        cpus = record.cpus
        memoryGB = record.memoryGB
        self.labels = labels
    }
}

struct SkipTrace: Encodable {
    enum Reason: String, Encodable {
        /// `isolation: strict`, or a host runner for an account that covers many repositories.
        case refused
        /// A floor whose image is not built.
        case unprepared
        /// The host is short of CPU or memory.
        case pressure
        case disk
        /// Tasks and other fleets hold the room.
        case shared
        case draining
    }

    var slot: SlotTrace
    var reason: Reason
    var detail: String?
}

struct RetireTrace: Encodable {
    var record: VMRecord
}

struct CadenceTrace: Encodable {
    struct Budget: Encodable {
        var remaining: Int
        var limit: Int
        var resetAt: Date
    }

    var base: Int
    var idle: Bool
    var paused: Bool
    var budget: Budget?
    var now: Date
    var seconds: Int
    var slowdown: String?
}

struct BackoffTrace: Encodable {
    var runtime: String
    var failures: Int
    var holdSeconds: TimeInterval
}
