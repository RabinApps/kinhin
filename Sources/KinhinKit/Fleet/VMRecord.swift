import Foundation

/// The prefix on every instance name kinhin mints, and the test for names that belong to this fleet. Release builds
/// always use `kinhin-`; a debug build can override it so the e2e suite's daemon mints and recognises only its own.
public enum InstanceNaming {
    /// The pre-rename prefix. Recognised as ours, but only alongside the default prefix.
    static let legacyPrefix = "orchard-"
    static let defaultPrefix = "kinhin-"
    /// Read once, at first use. Only a debug build honours `KINHIN_INSTANCE_PREFIX`.
    public static let prefix = resolvePrefix(environment: ProcessInfo.processInfo.environment)

    /// The prefix for `environment`. An invalid override stops the process rather than falling back: a fallback to
    /// `kinhin-` would let a debug daemon adopt and delete the fleet's own instances.
    static func resolvePrefix(environment: [String: String]) -> String {
        #if DEBUG
            guard let override = environment["KINHIN_INSTANCE_PREFIX"], !override.isEmpty else { return defaultPrefix }
            precondition(
                override.range(of: #"^[a-z][a-z0-9]{1,15}-\z"#, options: .regularExpression) != nil,
                "KINHIN_INSTANCE_PREFIX must be 2-16 lowercase letters or digits ending in '-', got '\(override)'")
            return override
        #else
            return defaultPrefix
        #endif
    }

    /// Whether a runtime instance name belongs to this fleet: the current prefix, or the pre-rename one.
    public static func isOurs(_ name: String) -> Bool {
        name.hasPrefix(prefix) || (prefix == defaultPrefix && name.hasPrefix(legacyPrefix))
    }

    /// What a generated instance name matches: `<prefix><unix-ts>-<hex>`.
    static let generatedNamePattern = #"^\#(prefix)\d{9,11}-[0-9a-f]{4,8}$"#

    /// Whether kinhin generated `name`, now or before the rename. An instance with no record is taken over only then: a
    /// person may have named their own container or VM `kinhin-something`.
    static func isGenerated(_ name: String) -> Bool {
        let current =
            prefix == defaultPrefix && name.hasPrefix(legacyPrefix)
            ? defaultPrefix + name.dropFirst(legacyPrefix.count) : name
        return current.range(of: generatedNamePattern, options: .regularExpression) != nil
    }
}

/// One job executing on one of a VM's runners. A multi-runner VM can carry several at once.
public struct RunningJobStamp: Codable, Sendable, Equatable {
    /// The forge-side runner name: the VM id, or `<vmid>-r<N>` on a multi-runner VM.
    public var runner: String
    public var job: String
    /// Set in org scope only (repo scope stamps the job alone).
    public var repo: String?
    /// When the forge queued and when it started the job, for the forges that report them. Nil from a daemon
    /// predating the fields.
    public var enqueuedAt: Date?
    public var startedAt: Date?

    public init(
        runner: String, job: String, repo: String? = nil, enqueuedAt: Date? = nil, startedAt: Date? = nil
    ) {
        self.runner = runner
        self.job = job
        self.repo = repo
        self.enqueuedAt = enqueuedAt
        self.startedAt = startedAt
    }
}

/// Tracked state for one VM. Persisted as JSON for crash recovery.
public struct VMRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: String  // tart VM name, e.g. "kinhin-1717000000-a1b2"
    public var phase: VMPhase
    public var createdAt: Date
    public var updatedAt: Date
    public var runnerName: String?
    public var ip: String?
    /// Forge this VM serves ("github" | "gitea").
    public var platform: String?
    /// Execution runtime backing this instance (a `RuntimeID` raw value:
    /// "tart", "appleContainer", "docker", "host"). Nil on old records → treated as tart on read.
    public var runtime: String?
    /// `runtime` as a known `RuntimeID`; nil when unrecorded or from a newer daemon's unknown runtime.
    /// `runtime` stays a `String` on the wire so such records still decode.
    public var runtimeID: RuntimeID? {
        get { runtime.flatMap(RuntimeID.init(rawValue:)) }
        set { runtime = newValue?.rawValue }
    }
    public var job: String?
    /// Spawned into the warm pool: the lifecycle stops at `warm` after boot instead of registering.
    /// Cleared when a job claims the instance.
    public var pooled: Bool?
    /// A booted instance whose runner waits for a job to register for (`ForgeWithJobAcquisition`): it is `ready` and
    /// idle but not registered, so a restart registers it rather than watching for its runner.
    public var awaitingJob: Bool?
    /// Its job is done and it stays online only until its replacement is (`FleetEngine.awaitsReplacement`). The scale
    /// plan counts the room it takes, but not as a runner. Nil on every other record.
    public var retiring: Bool?
    /// The derived per-project image this instance was cloned from (nil =
    /// the fleet's base image). Recovery re-derives the route from it.
    public var image: String?
    /// The named `container.pools:` entry this Apple container instance runs in: its image, shape, flags and labels.
    /// Nil for the single pool of a `container:` section without `pools:`, and for every other runtime. Persisted, so
    /// a daemon restart drives the instance as the pool it was started in; an instance adopted without a record, or
    /// whose pool was removed, runs as the default pool (`ContainerConfig.defaultPool`).
    public var pool: String?
    /// The CPUs and memory this instance was started with, so a later size change still accounts for it as it is.
    /// Nil on older records and adopted instances, which count at the current configured size.
    public var cpus: Int?
    public var memoryGB: Int?
    /// The size its job asked for in its labels, which its runner registers with (`job_resources:`); `cpus` and
    /// `memoryGB` are then that size for good. Nil on every instance of the configured size.
    public var requested: JobResources?
    /// The `isolation:` mode the instance was built with (see `FleetEngine+Isolation`). Nil on older records.
    public var isolation: String?
    /// Its runner stays on this Mac and gets a fresh VM, under this id, for each step (`OutsideRunner`): between steps no
    /// such VM exists. Nil on every other record.
    public var outsideRunner: Bool?
    /// How many runners the instance registers. Nil on older records and adopted instances.
    public var runners: Int?
    /// What `tart_softnet`, `runner_sandbox` and `runner_user_sudo` came to for this instance: booted behind Softnet,
    /// runners sandboxed, runner users given sudo. Nil on older records and adopted instances, which count as having
    /// neither Softnet nor the sandbox, and as having sudo (`FleetEngine.meetsSettings`).
    public var softnet: Bool?
    public var sandbox: Bool?
    public var runnerSudo: Bool?
    /// Repositories with a job currently executing on this VM (org scope
    /// attribution, stamped by the reconcile loop from in-progress jobs;
    /// nil when nothing is running or the scope is a single repo).
    public var repos: [String]?
    /// Every job currently executing on this VM, one per busy runner, ordered by runner name. `job` is the first
    /// one's name, kept for surfaces and daemons that predate this field. Nil when nothing is running.
    public var runningJobs: [RunningJobStamp]?
    /// Why a busy VM has no job name: its runners report busy, but the forge's in-progress runs in the polled set
    /// carry none of their jobs (the job's repository may be outside the polled set, or the forge has not listed it
    /// yet). Names the runner(s). Nil when the VM is attributed, or not busy.
    public var unattributedReason: String?
    /// Live CPU/RAM, stamped onto status reads only (never persisted). Nil
    /// when not measurable or from a daemon predating the field.
    public var usage: ResourceUsage?
    /// Forge response bodies and guest stderr end up here; they are masked on
    /// assignment so status RPCs, the UI and Shortcuts never carry a token.
    public var error: String? {
        didSet { if let error, LogRedactor.redact(error) != error { self.error = LogRedactor.redact(error) } }
    }

    /// Whether several runners share this instance's guest. In a shared macOS Tart VM kinhin stops the guest agent
    /// (`RunnerBootstrap.stopGuestAgentScript`), so `tart exec` fails and kinhin works over SSH. The same rule serves
    /// a shared Linux guest, which keeps its agent but answers on SSH as well.
    var sharesGuest: Bool { (runners ?? 1) > 1 }

    public init(id: String, phase: VMPhase = .cloning, createdAt: Date = Date()) {
        self.id = id
        self.phase = phase
        self.createdAt = createdAt
        self.updatedAt = createdAt
    }

    /// Ids kinhin generates are `kinhin-<ts>-<hex>`; anything else (a stray
    /// runner name, `..` segments) is never an instance of ours.
    static func isValidID(_ id: String) -> Bool {
        id.range(of: #"^\#(InstanceNaming.prefix)[A-Za-z0-9._-]+\z"#, options: .regularExpression) != nil
            && !id.contains("..")
    }

    static func newName(now: Date = Date()) -> String {
        let ts = Int(now.timeIntervalSince1970)
        // 32 bits of entropy: names are drawn in bursts (scale-up) within the
        // same second, so 16 bits collided observably under test.
        let suffix = String(format: "%08x", UInt32.random(in: 0..<UInt32.max))
        return "\(InstanceNaming.prefix)\(ts)-\(suffix)"
    }
}
