import Foundation

/// Why a task run ended, was skipped or was missed. Saved in the run record and the schedule state as structured
/// data; the English description is for the CLI and the app localizes each case.
public enum TaskRunReason: Codable, Equatable, Sendable {
    /// How a run failure started.
    public enum Failure: Codable, Equatable, Sendable {
        case taskError(TaskError)
        case couldNotLock(detail: String)
        case couldNotStart(detail: String)
        case lostTask(detail: String)
        case didNotStart

        public var englishDescription: String {
            switch self {
            case .taskError(let error): return error.errorDescription ?? "task failed"
            case .couldNotLock(let detail): return "could not lock the task: \(detail)"
            case .couldNotStart(let detail): return "could not start: \(detail)"
            case .lostTask(let detail): return "lost the task: \(detail)"
            case .didNotStart: return "did not start"
            }
        }

        public func redacted() -> Failure {
            switch self {
            case .taskError(let error): return .taskError(error.redacted())
            case .couldNotLock(let detail): return .couldNotLock(detail: LogRedactor.redact(detail))
            case .couldNotStart(let detail): return .couldNotStart(detail: LogRedactor.redact(detail))
            case .lostTask(let detail): return .lostTask(detail: LogRedactor.redact(detail))
            case .didNotStart: return .didNotStart
            }
        }
    }

    /// Why a run was skipped before it started.
    public enum SkipReason: String, Codable, Equatable, Sendable {
        case alreadyRunning
        case queueFull
    }

    case exited(code: Int32)
    case timedOut(timeout: TimeInterval)
    case cancelled
    case interrupted
    case skipped(SkipReason)
    case missed(count: Int, since: Date)
    case failed(Failure)
    /// A message saved before reasons were structured, or written by a newer kinhin.
    case legacy(String)

    public var englishDescription: String {
        switch self {
        case .exited(let code): return "exited with code \(code)"
        case .timedOut(let timeout):
            return "exceeded the \(TaskDuration.format(timeout)) timeout and was stopped"
        case .cancelled: return "cancelled"
        case .interrupted: return "interrupted: the process running it ended"
        case .skipped(.alreadyRunning):
            return "skipped: an earlier run is still going (concurrency: forbid)"
        case .skipped(.queueFull):
            return "skipped: the queue of waiting runs is full"
        case .missed(let count, let since):
            let runs = count == 1 ? "run" : "runs"
            return "missed \(count) scheduled \(runs) since \(since.formatted(.iso8601)) while kinhin was not running"
        case .failed(let failure): return failure.englishDescription
        case .legacy(let message): return message
        }
    }

    /// The reason with every free-form detail redacted before it is saved.
    public func redacted() -> TaskRunReason {
        switch self {
        case .failed(let failure): return .failed(failure.redacted())
        case .legacy(let message): return .legacy(LogRedactor.redact(message))
        default: return self
        }
    }
}
