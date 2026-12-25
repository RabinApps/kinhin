import Foundation

/// How strongly a task's run is walled off from this Mac.
public enum TaskIsolation: String, Codable, Sendable, CaseIterable {
    /// A fresh instance per run, destroyed afterwards.
    case strict
    /// An instance shared between runs of the same task.
    case shared
    /// The host itself, no isolation.
    case none

    /// Whether a task with this isolation can export a secret as an environment variable. Only `strict` keeps the
    /// environment inside its own VM, container or sandbox user; `shared` and `none` run as your user, where another
    /// job of your user can read the environment.
    public var allowsEnvSecrets: Bool { self == .strict }
}

/// What a task does when a slot comes due while an earlier run of it is still going.
public enum TaskConcurrency: String, Codable, Sendable, CaseIterable {
    /// Skip the slot.
    case forbid
    /// Hold one run and start it when the current one ends.
    case queue
    /// Start another run beside it.
    case allow
}

/// What a task does for slots that came due while the daemon was not running (the Mac slept, kinhin restarted).
public enum TaskMissedPolicy: String, Codable, Sendable, CaseIterable {
    /// Record the miss, do not run.
    case skip
    /// Run once now, however many slots were missed.
    case runOnce = "run-once"
}

/// The runtime layer a task runs on.
public enum TaskRuntimeKind: String, Codable, Sendable, CaseIterable {
    case tart, container, docker, sandboxed
}

/// One validated `tasks:` entry. A task with no `schedule` is ad hoc: it runs only on `kinhin task run`.
public struct TaskDefinition: Codable, Sendable, Equatable, Identifiable {
    public var name: String
    /// A shell command line or the path of a script.
    public var run: String
    public var schedule: TaskSchedule?
    public var runtime: TaskRuntimeKind?
    public var image: String?
    public var isolation: TaskIsolation
    /// What the sandbox allows, when the task runs in it.
    public var profile: SandboxProfile
    /// Seconds a run may take before it is cancelled.
    public var timeout: TimeInterval
    /// Extra attempts after a failed one.
    public var retries: Int
    public var concurrency: TaskConcurrency
    public var missed: TaskMissedPolicy
    /// Literal environment variables.
    public var env: [String: String]
    /// Variable and file name -> Keychain item and delivery. The values never appear in the config, argv or logs.
    public var secrets: [String: TaskSecret]
    /// Hosts the task may reach (`example.com`, `*.example.com`); empty = no restriction stated.
    public var network: [String]
    /// Folders and files a sandboxed task may read besides its run directory and tools, absolute or `~/…`.
    public var allowRead: [String]
    /// Whether a sandboxed task's HTTPS is decrypted by the sandbox's proxy, which then refuses a request that names
    /// another host than the one it is sent to. Off unless the task asks: programs that pin certificates stop working.
    public var inspectTLS: Bool
    /// Paths (globs) relative to the task's working directory, copied out of the instance after the run.
    public var artifacts: [String]
    /// Alert on a failed or missed run.
    public var notify: Bool

    public var id: String { name }

    public static let defaultTimeout: TimeInterval = 3_600
    public static let maxRetries = 10

    public init(
        name: String, run: String, schedule: TaskSchedule? = nil, runtime: TaskRuntimeKind? = nil,
        image: String? = nil, isolation: TaskIsolation = .strict, timeout: TimeInterval = defaultTimeout,
        retries: Int = 0, concurrency: TaskConcurrency = .forbid, missed: TaskMissedPolicy = .skip,
        env: [String: String] = [:], secrets: [String: TaskSecret] = [:], network: [String] = [],
        artifacts: [String] = [], notify: Bool = true, profile: SandboxProfile = .generic, allowRead: [String] = [],
        inspectTLS: Bool = false
    ) {
        self.profile = profile
        self.allowRead = allowRead
        self.inspectTLS = inspectTLS
        self.name = name
        self.run = run
        self.schedule = schedule
        self.runtime = runtime
        self.image = image
        self.isolation = isolation
        self.timeout = timeout
        self.retries = retries
        self.concurrency = concurrency
        self.missed = missed
        self.env = env
        self.secrets = secrets
        self.network = network
        self.artifacts = artifacts
        self.notify = notify
    }

    /// Whether `DefaultTaskExecutor` runs this task under `srt`: `shared` without a VM or container runtime, or
    /// `strict` with `runtime: sandboxed` spelled out.
    var runsSandboxed: Bool {
        switch (isolation, runtime) {
        case (.shared, nil), (.shared, .sandboxed), (.strict, .sandboxed): return true
        default: return false
        }
    }

    /// Text that changes when the schedule does, so persisted next-run times are recomputed after an edit.
    var scheduleFingerprint: String { schedule?.summary ?? "" }
}

// MARK: - Codable (the schedule is stored as its spelling)

extension TaskSchedule: Codable {
    private enum CodingKeys: String, CodingKey { case cron, timezone, every }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let every = try container.decodeIfPresent(Double.self, forKey: .every) {
            self = .every(every)
            return
        }
        let expression = try CronExpression(try container.decode(String.self, forKey: .cron))
        let name = try container.decode(String.self, forKey: .timezone)
        guard let zone = TimeZone(identifier: name) else { throw TaskError.invalidTimeZone(name) }
        self = .cron(expression, timeZone: zone)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .every(let interval): try container.encode(interval, forKey: .every)
        case .cron(let expression, let zone):
            try container.encode(expression.source, forKey: .cron)
            try container.encode(zone.identifier, forKey: .timezone)
        }
    }
}
