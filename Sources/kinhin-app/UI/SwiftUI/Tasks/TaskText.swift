import KinhinKit
import SwiftUI

/// The localized words for task values, shared by the Tasks page, the Isolation pages and the status menu.
enum TaskText {
    static func badge(_ mode: TaskRunMode) -> String {
        switch mode {
        case .virtualMachine:
            return String(
                localized: "VM", bundle: .l10n, comment: "Isolation badge: runs in a fresh VM or container")
        case .sandboxed:
            return String(localized: "Sandboxed", bundle: .l10n, comment: "Isolation badge: runs in the sandbox")
        case .dockerContainer:
            return String(
                localized: "Docker", bundle: .l10n,
                comment: "Isolation badge: runs in a fresh Docker container, which shares its kernel. Keep verbatim.")
        case .unisolated:
            return String(localized: "Unisolated", bundle: .l10n, comment: "Isolation badge: no isolation at all")
        case .unavailable:
            return String(
                localized: "Can't run", bundle: .l10n,
                comment: "Isolation badge: the runtime cannot give the isolation asked for (strict with Docker)")
        }
    }

    static func tone(_ mode: TaskRunMode) -> Chip.Tone {
        switch mode {
        case .virtualMachine: return .ok
        case .sandboxed: return .accent
        case .dockerContainer: return .neutral
        case .unisolated: return .error
        case .unavailable: return .warn
        }
    }

    /// Like `badge(_ mode:)`, but a sandboxed task says which account it runs as.
    static func badge(_ task: TaskDefinition) -> String {
        switch task.sandboxAccount {
        case .separate:
            return String(
                localized: "Sandbox user", bundle: .l10n,
                comment: "Isolation badge: runs in the sandbox as a separate macOS user")
        case .yours:
            return String(
                localized: "Sandbox (you)", bundle: .l10n,
                comment: "Isolation badge: runs in the sandbox as your own macOS user")
        case nil: return badge(task.runMode)
        }
    }

    static func tone(_ task: TaskDefinition) -> Chip.Tone {
        task.sandboxAccount == .yours ? .neutral : tone(task.runMode)
    }

    static func status(_ status: TaskRunStatus?) -> String {
        switch status {
        case nil: return String(localized: "never run", bundle: .l10n, comment: "Task result: no run yet")
        case .running: return String(localized: "running", bundle: .l10n, comment: "Task result")
        case .succeeded: return String(localized: "succeeded", bundle: .l10n, comment: "Task result")
        case .failed: return String(localized: "failed", bundle: .l10n, comment: "Task result")
        case .timedOut: return String(localized: "timed out", bundle: .l10n, comment: "Task result")
        case .cancelled: return String(localized: "cancelled", bundle: .l10n, comment: "Task result")
        case .skipped: return String(localized: "skipped", bundle: .l10n, comment: "Task result")
        case .missed: return String(localized: "missed", bundle: .l10n, comment: "Task result")
        }
    }

    static func tone(_ status: TaskRunStatus?) -> Chip.Tone {
        switch status {
        case .running: return .accent
        case .succeeded: return .ok
        case .failed, .timedOut: return .error
        case .missed: return .warn
        case nil, .cancelled, .skipped: return .neutral
        }
    }

    static func trigger(_ trigger: TaskRunTrigger) -> String {
        switch trigger {
        case .schedule: return String(localized: "schedule", bundle: .l10n, comment: "What started a task run")
        case .manual: return String(localized: "manual", bundle: .l10n, comment: "What started a task run")
        case .catchUp:
            return String(
                localized: "missed → run once", bundle: .l10n,
                comment: "What started a task run: catching up after a missed slot")
        case .check:
            return String(
                localized: "check", bundle: .l10n,
                comment: "What started a task run: a check run from the task page")
        }
    }

    static func schedule(_ schedule: TaskSchedule?) -> String {
        switch schedule {
        case nil:
            return String(localized: "Run by hand", bundle: .l10n, comment: "A task without a schedule")
        case .every(let interval):
            let every = TaskDuration.format(interval)
            return String(
                localized: "Every \(every)", bundle: .l10n,
                comment: "Task schedule; %@ is a short interval such as 6h")
        case .cron(let expression, let zone):
            return "\(expression.source) · \(zone.identifier)"
        }
    }

    static func concurrency(_ value: TaskConcurrency) -> String {
        switch value {
        case .forbid: return String(localized: "Skip the new run", bundle: .l10n, comment: "Overlap policy")
        case .queue: return String(localized: "Queue the new run", bundle: .l10n, comment: "Overlap policy")
        case .allow: return String(localized: "Run both", bundle: .l10n, comment: "Overlap policy")
        }
    }

    static func missed(_ value: TaskMissedPolicy) -> String {
        switch value {
        case .skip: return String(localized: "Skip it", bundle: .l10n, comment: "Missed-run policy")
        case .runOnce: return String(localized: "Run once on wake", bundle: .l10n, comment: "Missed-run policy")
        }
    }
}

struct IsolationBadge: View {
    private let text: String
    private let tone: Chip.Tone

    /// For what is not a task, such as a host route.
    init(mode: TaskRunMode) {
        text = TaskText.badge(mode)
        tone = TaskText.tone(mode)
    }

    init(task: TaskDefinition) {
        text = TaskText.badge(task)
        tone = TaskText.tone(task)
    }

    var body: some View { Chip(verbatim: text, tone: tone) }
}
