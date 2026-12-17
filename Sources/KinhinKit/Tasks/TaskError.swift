import Foundation

/// The one error type of the Tasks domain (scheduled and ad-hoc tasks): parsing a schedule, running a task, and the
/// stores behind it. Every reason is structured data so the app can localize it; `errorDescription` is the English
/// text for the CLI.
public enum TaskError: LocalizedError, Equatable, Codable, Sendable {
    case invalidCron(TaskCronError)
    case invalidDuration(String)
    case invalidTimeZone(String)
    case unknownTask(String)
    /// A task of this name is already in the config.
    case duplicateTask(String)
    /// The requested runtime cannot provide the requested isolation. Fails closed: the task is never run on the host instead.
    case isolationUnavailable(TaskIsolation, isMacOSHost: Bool)
    /// A `secrets:` reference names a Keychain item that is not stored.
    case secretMissing(env: String, item: String)
    /// Several `secrets:` references name Keychain items that are not stored.
    case secretsMissing([TaskMissingSecret])
    /// The sandbox refused or could not start the task. Nothing was run.
    case sandbox(TaskSandboxProblem)
    /// A VM or container cannot give the task what it asks for. Nothing less protected is used instead.
    case runtime(TaskRuntimeProblem)
    /// `concurrency: forbid` and a run of the task is still going.
    case alreadyRunning(String)
    case store(TaskStoreProblem)
    /// The picked file or folder cannot become a task: a binary file, a file over the size cap, or nothing to run.
    case unsupportedSource(URL, TaskSourceProblem)
    /// The picked file or folder is not there, or cannot be read.
    case unreadableSource(URL, TaskSourceProblem)
    /// A check cannot run here: the task asks for a runtime no executor provides.
    case checkUnavailable(TaskCheckProblem)

    public var errorDescription: String? {
        switch self {
        case .invalidCron(let problem): return "invalid cron expression: \(problem.englishDescription)"
        case .invalidDuration(let raw):
            return "invalid duration '\(raw)': use a number and a unit, such as 90s, 30m, 6h or 1d"
        case .invalidTimeZone(let name): return "unknown time zone '\(name)': use an IANA name such as Europe/London"
        case .unknownTask(let name): return "no task named '\(name)' (tasks: in the config)"
        case .duplicateTask(let name): return "a task named '\(name)' already exists"
        case .isolationUnavailable(let isolation, let isMacOSHost):
            guard isMacOSHost else {
                return
                    "this Linux host has no Tart VMs or Apple containers, so the task was not run. Use runtime: docker, "
                    + "or isolation: shared with runtime: sandboxed"
            }
            return
                "isolation '\(isolation.rawValue)' needs a VM, a microVM or the sandbox, and on a Mac all Docker "
                + "containers share one VM; the task was not run. Use runtime: tart or container, or accept the shared "
                + "kernel with isolation: shared"
        case .sandbox(let problem): return problem.englishDescription
        case .runtime(let problem): return problem.englishDescription
        case .secretMissing(let env, let item):
            return
                "secret \(env) is not stored: no \(KeychainTokenStore.itemNoun) '\(item)'; store it with `kinhin task set-secret \(item)`"
        case .secretsMissing(let items):
            return "secrets not stored: " + items.map(\.englishDescription).joined(separator: ", ")
                + "; store each with `kinhin task set-secret ITEM`"
        case .alreadyRunning(let name): return "task '\(name)' is already running (concurrency: forbid)"
        case .store(let problem): return "task store: \(problem.englishDescription)"
        case .unsupportedSource(let url, let problem):
            return "cannot build a task from \(url.path): \(problem.englishDescription)"
        case .unreadableSource(let url, let problem):
            return "cannot read \(url.path): \(problem.englishDescription)"
        case .checkUnavailable(let problem): return "cannot check the task: \(problem.englishDescription)"
        }
    }

    /// The error with every free-form detail redacted before it is saved in a run record.
    public func redacted() -> TaskError {
        switch self {
        case .sandbox(let problem): return .sandbox(problem.redacted())
        case .runtime(let problem): return .runtime(problem.redacted())
        case .store(let problem): return .store(problem.redacted())
        case .unsupportedSource(let url, let problem): return .unsupportedSource(url, problem.redacted())
        case .unreadableSource(let url, let problem): return .unreadableSource(url, problem.redacted())
        case .secretsMissing(let items): return .secretsMissing(items.map { $0.redacted() })
        default: return self
        }
    }
}
