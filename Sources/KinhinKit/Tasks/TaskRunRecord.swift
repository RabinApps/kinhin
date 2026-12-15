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
    /// Why a run failed, was skipped or missed.
    public var reason: TaskRunReason?
    /// Paths of the collected artifacts, relative to the run's artifact directory.
    public var artifacts: [String]

    /// The English message for the CLI. Stored runs carry `reason`; this spells it out.
    public var message: String? {
        get { reason?.englishDescription }
        set { reason = newValue.map { TaskRunReason.legacy(LogRedactor.redact($0)) } }
    }

    public init(
        id: String, task: String, trigger: TaskRunTrigger, scheduledFor: Date? = nil, startedAt: Date,
        endedAt: Date? = nil, status: TaskRunStatus, attempts: Int = 1, exitCode: Int32? = nil,
        message: String? = nil, reason: TaskRunReason? = nil, artifacts: [String] = []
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
        if let reason {
            self.reason = reason.redacted()
        } else if let message {
            self.reason = .legacy(LogRedactor.redact(message))
        } else {
            self.reason = nil
        }
        self.artifacts = artifacts
    }

    /// A short id for a run (8 hex characters), as shown by `task history`.
    public static func newID() -> String { String(UUID().uuidString.lowercased().prefix(8)) }

    public var duration: TimeInterval? { endedAt.map { $0.timeIntervalSince(startedAt) } }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id, task, trigger, scheduledFor, startedAt, endedAt, status, attempts, exitCode, reason, message, artifacts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        task = try container.decode(String.self, forKey: .task)
        trigger = try container.decode(TaskRunTrigger.self, forKey: .trigger)
        scheduledFor = try container.decodeIfPresent(Date.self, forKey: .scheduledFor)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        status = try container.decode(TaskRunStatus.self, forKey: .status)
        attempts = try container.decode(Int.self, forKey: .attempts)
        exitCode = try container.decodeIfPresent(Int32.self, forKey: .exitCode)
        if let stored = try container.decodeIfPresent(TaskRunReason.self, forKey: .reason) {
            reason = stored.redacted()
        } else if let legacy = try container.decodeIfPresent(String.self, forKey: .message) {
            reason = .legacy(LogRedactor.redact(legacy))
        } else {
            reason = nil
        }
        artifacts = try container.decodeIfPresent([String].self, forKey: .artifacts) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(task, forKey: .task)
        try container.encode(trigger, forKey: .trigger)
        try container.encodeIfPresent(scheduledFor, forKey: .scheduledFor)
        try container.encode(startedAt, forKey: .startedAt)
        try container.encodeIfPresent(endedAt, forKey: .endedAt)
        try container.encode(status, forKey: .status)
        try container.encode(attempts, forKey: .attempts)
        try container.encodeIfPresent(exitCode, forKey: .exitCode)
        try container.encodeIfPresent(reason, forKey: .reason)
        try container.encode(artifacts, forKey: .artifacts)
    }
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
    /// Why the last run failed or was missed, as structured data.
    public var lastReason: TaskRunReason?

    /// The English wording for alerts and the CLI. Stored state carries `lastReason`.
    public var lastMessage: String? {
        get { lastReason?.englishDescription }
        set { lastReason = newValue.map { TaskRunReason.legacy(LogRedactor.redact($0)) } }
    }

    public init(
        nextRun: Date? = nil, fingerprint: String = "", lastRunID: String? = nil, lastStatus: TaskRunStatus? = nil,
        lastRunAt: Date? = nil, lastSuccessAt: Date? = nil, lastMessage: String? = nil,
        lastReason: TaskRunReason? = nil
    ) {
        self.nextRun = nextRun
        self.fingerprint = fingerprint
        self.lastRunID = lastRunID
        self.lastStatus = lastStatus
        self.lastRunAt = lastRunAt
        self.lastSuccessAt = lastSuccessAt
        if let lastReason {
            self.lastReason = lastReason.redacted()
        } else if let lastMessage {
            self.lastReason = .legacy(LogRedactor.redact(lastMessage))
        } else {
            self.lastReason = nil
        }
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case nextRun, fingerprint, lastRunID, lastStatus, lastRunAt, lastSuccessAt, lastReason, lastMessage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        nextRun = try container.decodeIfPresent(Date.self, forKey: .nextRun)
        fingerprint = try container.decodeIfPresent(String.self, forKey: .fingerprint) ?? ""
        lastRunID = try container.decodeIfPresent(String.self, forKey: .lastRunID)
        lastStatus = try container.decodeIfPresent(TaskRunStatus.self, forKey: .lastStatus)
        lastRunAt = try container.decodeIfPresent(Date.self, forKey: .lastRunAt)
        lastSuccessAt = try container.decodeIfPresent(Date.self, forKey: .lastSuccessAt)
        if let stored = try container.decodeIfPresent(TaskRunReason.self, forKey: .lastReason) {
            lastReason = stored.redacted()
        } else if let legacy = try container.decodeIfPresent(String.self, forKey: .lastMessage) {
            lastReason = .legacy(LogRedactor.redact(legacy))
        } else {
            lastReason = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(nextRun, forKey: .nextRun)
        try container.encode(fingerprint, forKey: .fingerprint)
        try container.encodeIfPresent(lastRunID, forKey: .lastRunID)
        try container.encodeIfPresent(lastStatus, forKey: .lastStatus)
        try container.encodeIfPresent(lastRunAt, forKey: .lastRunAt)
        try container.encodeIfPresent(lastSuccessAt, forKey: .lastSuccessAt)
        try container.encodeIfPresent(lastReason, forKey: .lastReason)
    }
}

/// A request for a run that `kinhin task run` left for the daemon.
public struct TaskTriggerRequest: Codable, Sendable, Equatable {
    public var id: String
    public var task: String
    public var requestedAt: Date
}
