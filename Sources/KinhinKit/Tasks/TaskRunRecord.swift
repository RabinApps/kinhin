import Foundation

/// How a run ended (or that it is still going).
public enum TaskRunStatus: String, Codable, Sendable, CaseIterable {
    case running, succeeded, failed, timedOut, cancelled
    /// A slot that came due while an earlier run was going and `concurrency: forbid`, or while the task was disabled.
    case skipped
    /// Slots that came due while the daemon was not running, with `missed: skip`.
    case missed

    /// A run that counts against the task's health (raises an alert when `notify` is on).
    public var isFailure: Bool { self == .failed || self == .timedOut || self == .missed }
}

/// What started a run.
public enum TaskRunTrigger: String, Codable, Sendable {
    case schedule
    /// `kinhin task run`.
    case manual
    /// `missed: run-once` catching up after the Mac slept or kinhin restarted.
    case catchUp = "catch-up"
    /// `kinhin task check`: one run that proves the runner has the tools the task needs. Never scheduled.
    case check
}

/// One entry of a task's history.
public struct TaskRunRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var task: String
    public var trigger: TaskRunTrigger
    /// The slot this run answers, for scheduled and catch-up runs.
    public var scheduledFor: Date?
    public var startedAt: Date
    public var endedAt: Date?
    public var status: TaskRunStatus
    /// Attempts used, counting the first.
    public var attempts: Int
    public var exitCode: Int32?
    /// Why a run failed, was skipped or missed. Already redacted.
    public var message: String?
    /// Paths of the collected artifacts, relative to the run's artifact directory.
    public var artifacts: [String]

    public init(
        id: String, task: String, trigger: TaskRunTrigger, scheduledFor: Date? = nil, startedAt: Date,
        endedAt: Date? = nil, status: TaskRunStatus, attempts: Int = 1, exitCode: Int32? = nil,
        message: String? = nil, artifacts: [String] = []
    ) {
        self.id = id
        self.task = task
        self.trigger = trigger
        self.scheduledFor = scheduledFor
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.status = status
        self.attempts = attempts
        self.exitCode = exitCode
        self.message = message.map(LogRedactor.redact)
        self.artifacts = artifacts
    }

    /// A short id for a run (8 hex characters), as shown by `task history`.
    public static func newID() -> String { String(UUID().uuidString.lowercased().prefix(8)) }

    public var duration: TimeInterval? { endedAt.map { $0.timeIntervalSince(startedAt) } }
}

/// What the scheduler remembers about one task between ticks and restarts.
public struct TaskScheduleState: Codable, Sendable, Equatable {
    /// The next slot; nil for an ad-hoc task or one that has no future slot.
    public var nextRun: Date?
    /// `TaskDefinition.scheduleFingerprint` when `nextRun` was computed: a changed schedule recomputes it.
    public var fingerprint: String
    public var lastRunID: String?
    public var lastStatus: TaskRunStatus?
    public var lastRunAt: Date?
    public var lastSuccessAt: Date?
    /// Why the last run failed or was missed.
    public var lastMessage: String?

    public init(
        nextRun: Date? = nil, fingerprint: String = "", lastRunID: String? = nil, lastStatus: TaskRunStatus? = nil,
        lastRunAt: Date? = nil, lastSuccessAt: Date? = nil, lastMessage: String? = nil
    ) {
        self.lastMessage = lastMessage
        self.nextRun = nextRun
        self.fingerprint = fingerprint
        self.lastRunID = lastRunID
        self.lastStatus = lastStatus
        self.lastRunAt = lastRunAt
        self.lastSuccessAt = lastSuccessAt
    }
}

/// A request for a run that `kinhin task run` left for the daemon.
public struct TaskTriggerRequest: Codable, Sendable, Equatable {
    public var id: String
    public var task: String
    public var requestedAt: Date
}
