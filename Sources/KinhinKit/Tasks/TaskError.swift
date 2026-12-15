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
    /// The requested runtime cannot provide the requested isolation. Fails closed: the task is never run on the host instead.
    case isolationUnavailable(TaskIsolation)
    /// A `secrets:` reference names a Keychain item that is not stored.
    case secretMissing(env: String, item: String)
    /// Several `secrets:` references name Keychain items that are not stored.
    case secretsMissing([String])
    /// The sandbox refused or could not start the task. Nothing was run.
    case sandbox(String)
    /// A VM or container cannot give the task what it asks for. Nothing less protected is used instead.
    case runtime(String)
    /// `concurrency: forbid` and a run of the task is still going.
    case alreadyRunning(String)
    case store(String)
    /// The picked file or folder cannot become a task: a binary file, a file over the size cap, or nothing to run.
    case unsupportedSource(URL, String)
    /// The picked file or folder is not there, or cannot be read.
    case unreadableSource(URL, String)
    /// A check cannot run here: the task asks for a runtime no executor provides.
    case checkUnavailable(String)

    public var errorDescription: String? {
        switch self {
        case .invalidCron(let why): return "invalid cron expression: \(why)"
        case .invalidDuration(let raw):
            return "invalid duration '\(raw)': use a number and a unit, such as 90s, 30m, 6h or 1d"
        case .invalidTimeZone(let name): return "unknown time zone '\(name)': use an IANA name such as Europe/London"
        case .unknownTask(let name): return "no task named '\(name)' (tasks: in the config)"
        case .duplicateTask(let name): return "a task named '\(name)' already exists"
        case .isolationUnavailable(let isolation):
            return
                "isolation '\(isolation.rawValue)' needs a VM, a microVM or the sandbox, and Docker containers share "
                + "one kernel; the task was not run. Use runtime: tart or container"
        case .sandbox(let why), .runtime(let why): return why
        case .secretMissing(let env, let item):
            return
                "secret \(env) is not stored: no Keychain item '\(item)'; store it with `kinhin task set-secret \(item)`"
        case .secretsMissing(let items):
            return "secrets not stored: " + items.joined(separator: ", ")
                + "; store each with `kinhin task set-secret ITEM`"
        case .alreadyRunning(let name): return "task '\(name)' is already running (concurrency: forbid)"
        case .store(let why): return "task store: \(why)"
        case .unsupportedSource(let url, let why): return "cannot build a task from \(url.path): \(why)"
        case .unreadableSource(let url, let why): return "cannot read \(url.path): \(why)"
        case .checkUnavailable(let why): return "cannot check the task: \(why)"
        }
    }
}
