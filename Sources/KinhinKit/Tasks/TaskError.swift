import Foundation

/// The one error type of the Tasks domain (scheduled and ad-hoc tasks): parsing a schedule, running a task, and the
/// stores behind it.
public enum TaskError: LocalizedError, Equatable {
    case invalidCron(String)
    case invalidDuration(String)
    case invalidTimeZone(String)
    case unknownTask(String)
    /// A task of this name is already in the config.
    case duplicateTask(String)
    /// The requested isolation has no executor yet. Fails closed: the task is never run on the host instead.
    case isolationUnavailable(TaskIsolation)
    /// A `secrets:` reference names a Keychain item that is not stored.
    case secretMissing(env: String, item: String)
    /// `concurrency: forbid` and a run of the task is still going.
    case alreadyRunning(String)
    case store(String)

    public var errorDescription: String? {
        switch self {
        case .invalidCron(let why): return "invalid cron expression: \(why)"
        case .invalidDuration(let raw):
            return "invalid duration '\(raw)': use a number and a unit, such as 90s, 30m, 6h or 1d"
        case .invalidTimeZone(let name): return "unknown time zone '\(name)': use an IANA name such as Europe/London"
        case .unknownTask(let name): return "no task named '\(name)' (tasks: in the config)"
        case .duplicateTask(let name): return "a task named '\(name)' already exists"
        case .isolationUnavailable(let isolation):
            return "isolation '\(isolation.rawValue)' needs the sandbox runtime, which is not available in this build; "
                + "the task was not run. Set isolation: none to run it on this Mac without isolation"
        case .secretMissing(let env, let item):
            return
                "secret \(env) is not stored: no Keychain item '\(item)'; store it with `kinhin task set-secret \(item)`"
        case .alreadyRunning(let name): return "task '\(name)' is already running (concurrency: forbid)"
        case .store(let why): return "task store: \(why)"
        }
    }
}
