import Foundation
import KinhinKit

/// Localized messages for a saved task run's structured reason. The CLI keeps the English wording; the app maps each
/// case through its String Catalog so old and new runs read in the app's language.
enum TaskRunText {
    static func message(for run: TaskRunRecord) -> String? {
        run.reason.map { message(for: $0) }
    }

    static func message(for reason: TaskRunReason) -> String {
        switch reason {
        case .exited(let code):
            return String(
                localized: "exited with code \(code)", bundle: .l10n,
                comment: "Task run result: %lld is the process exit code")
        case .timedOut(let timeout):
            let limit = TaskDuration.format(timeout)
            return String(
                localized: "exceeded the \(limit) timeout and was stopped", bundle: .l10n,
                comment: "Task run result: %@ is a duration such as 1h or 30m")
        case .cancelled:
            return String(localized: "cancelled", bundle: .l10n, comment: "Task run result")
        case .interrupted:
            return String(
                localized: "interrupted: the process running it ended", bundle: .l10n,
                comment: "Task run result: the process running the task ended unexpectedly")
        case .skipped(.alreadyRunning):
            return String(
                localized: "skipped: an earlier run is still going (concurrency: forbid)", bundle: .l10n,
                comment: "Task run result: keep concurrency: forbid verbatim")
        case .skipped(.queueFull):
            return String(
                localized: "skipped: the queue of waiting runs is full", bundle: .l10n,
                comment: "Task run result: the waiting queue already holds the maximum runs")
        case .missed(let count, let since):
            let slot = since.formatted(.iso8601)
            return String(
                localized: "missed \(count) scheduled runs since \(slot) while kinhin was not running", bundle: .l10n,
                comment:
                    "Task run result; plural by number of missed runs; %@ is the first missed slot in ISO 8601 while kinhin was not running"
            )
        case .failed(let failure):
            return failureText(failure)
        case .legacy(let message):
            return message
        }
    }

    private static func failureText(_ failure: TaskRunReason.Failure) -> String {
        switch failure {
        case .taskError(let error):
            return TaskErrorText.message(for: error)
        case .couldNotLock(let detail):
            return String(
                localized: "could not lock the task: \(detail)", bundle: .l10n,
                comment: "Task run failure: %@ is the system detail")
        case .couldNotStart(let detail):
            return String(
                localized: "could not start: \(detail)", bundle: .l10n,
                comment: "Task run failure: %@ is the system detail")
        case .lostTask(let detail):
            return String(
                localized: "lost the task: \(detail)", bundle: .l10n,
                comment: "Task run failure: %@ is the system detail")
        case .didNotStart:
            return String(
                localized: "did not start", bundle: .l10n,
                comment: "Task run failure: the run never started")
        }
    }
}
