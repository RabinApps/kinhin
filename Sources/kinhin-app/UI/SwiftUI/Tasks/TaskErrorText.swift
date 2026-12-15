import Foundation
import KinhinKit

/// Localized messages for the `TaskError`s shown in the Tasks flow. KinhinKit keeps English descriptions for the CLI;
/// the app maps each case through its String Catalog.
///
/// Scope: only the message owned by `TaskError` is localized. Reason payloads supplied by KinhinKit (cron and source
/// details, sandbox/runtime/store text, check-unavailable detail) and `TaskRunRecord.message` values saved by
/// `TaskRunner` or the scheduler stay English and are shown after the localized wrapper. Localizing them needs
/// structured reasons from KinhinKit, not string matching here.
enum TaskErrorText {
    static func message(for error: Error) -> String {
        guard let error = error as? TaskError else { return error.localizedDescription }
        return message(for: error)
    }

    static func message(for error: TaskError) -> String {
        switch error {
        case .invalidCron(let why):
            return String(
                localized: "invalid cron expression: \(why)", bundle: .l10n,
                comment: "Task error: the cron schedule is invalid; %@ is why")
        case .invalidDuration(let raw):
            return String(
                localized: "invalid duration '\(raw)': use a number and a unit, such as 90s, 30m, 6h or 1d",
                bundle: .l10n,
                comment:
                    "Task error: the schedule duration cannot be read; %@ is the typed value. Keep 90s, 30m, 6h and 1d as examples."
            )
        case .invalidTimeZone(let name):
            return String(
                localized: "unknown time zone '\(name)': use an IANA name such as Europe/London", bundle: .l10n,
                comment: "Task error: %@ is the time zone name. Keep IANA and Europe/London verbatim.")
        case .unknownTask(let name):
            return String(
                localized: "no task named '\(name)' (tasks: in the config)", bundle: .l10n,
                comment: "Task error: %@ is the task name. Keep tasks: and config verbatim.")
        case .duplicateTask(let name):
            return String(
                localized: "a task named '\(name)' already exists", bundle: .l10n,
                comment: "Task error: %@ is the task name that is already in the config")
        case .isolationUnavailable(let isolation):
            return String(
                localized:
                    "isolation '\(isolation.rawValue)' needs a VM, a microVM or the sandbox, and Docker containers share one kernel; the task was not run. Use runtime: tart or container",
                bundle: .l10n,
                comment:
                    "Task error: %@ is the isolation name (strict, shared or sandboxed). Keep VM, Docker, runtime, tart and container verbatim."
            )
        case .sandbox(let why), .runtime(let why):
            return why
        case .secretMissing(let env, let item):
            return String(
                localized:
                    "secret \(env) is not stored: no Keychain item '\(item)'; store it with `kinhin task set-secret \(item)`",
                bundle: .l10n,
                comment:
                    "Task error: secret %@ has no Keychain item named %@; the last %@ repeats the item. Keep Keychain, kinhin, task set-secret and backticks verbatim."
            )
        case .secretsMissing(let items):
            let list = items.formatted(.list(type: .and))
            return String(
                localized: "secrets not stored: \(list); store each with `kinhin task set-secret ITEM`", bundle: .l10n,
                comment:
                    "Task error: %@ is a list of missing Keychain item names. Keep kinhin, task set-secret, ITEM and backticks verbatim."
            )
        case .alreadyRunning(let name):
            return String(
                localized: "task '\(name)' is already running (concurrency: forbid)", bundle: .l10n,
                comment: "Task error: %@ is the task name. Keep concurrency: forbid verbatim.")
        case .store(let why):
            return String(
                localized: "task store: \(why)", bundle: .l10n,
                comment: "Task error: %@ is the task store failure reason")
        case .unsupportedSource(let url, let why):
            return String(
                localized: "cannot build a task from \(url.path): \(why)", bundle: .l10n,
                comment: "Task error: %@ is the picked file or folder path; %@ is why it cannot be used")
        case .unreadableSource(let url, let why):
            return String(
                localized: "cannot read \(url.path): \(why)", bundle: .l10n,
                comment: "Task error: %@ is the picked file or folder path; %@ is why it cannot be read")
        case .checkUnavailable(let why):
            return String(
                localized: "cannot check the task: \(why)", bundle: .l10n,
                comment: "Task error: %@ is why the check cannot run here")
        }
    }
}
