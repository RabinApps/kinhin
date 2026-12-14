import Foundation
import KinhinKit
import Observation

/// What is typed into the New Task sheet, validated by the same rules as a `tasks:` entry (`TaskDraft`).
@MainActor
@Observable
final class NewTaskForm: Identifiable {
    enum Repeat: String, CaseIterable { case cron, every, manual }

    var name = ""
    var command = ""
    var repeats = Repeat.cron
    var cron = "0 2 * * *"
    var timeZone = TimeZone.current.identifier
    var every = "6h"
    var concurrency = TaskConcurrency.forbid
    var missed = TaskMissedPolicy.skip
    /// The three modes an executor exists for. Defaults to what a task that names no runtime gets in config.yaml.
    var mode = TaskRunMode.virtualMachine
    var consent = false
    var timeoutMinutes = 30
    var retries = 0
    var saveError: String?
    /// Whether the sandbox user a "Sandboxed" task runs as is there; nil until looked for.
    private(set) var sandboxUser: SandboxUserReadiness?
    @ObservationIgnored var sandboxUserProbe: @Sendable () async throws -> SandboxUserReadiness = {
        try await SandboxUserReadiness.probe()
    }

    func checkSandboxUser() async {
        do {
            sandboxUser = try await sandboxUserProbe()
        } catch {
            // Only cancellation throws; choosing Sandboxed again probes again.
            sandboxUser = nil
        }
    }

    func draft() -> TaskDraft {
        var draft = TaskDraft()
        draft.name = name
        draft.run = command
        switch repeats {
        case .cron:
            draft.cron = cron
            draft.timezone = timeZone
        case .every: draft.every = every
        case .manual: break
        }
        switch mode {
        case .unisolated: draft.isolation = TaskIsolation.none.rawValue
        // `strict` runs sandboxed only when the runtime says so; without a runtime it gets a fresh VM.
        case .sandboxed: draft.runtime = TaskRuntimeKind.sandboxed.rawValue
        case .virtualMachine, .unavailable: break
        }
        draft.timeout = "\(timeoutMinutes)m"
        draft.retries = retries
        draft.concurrency = concurrency.rawValue
        draft.missed = missed.rawValue
        return draft
    }

    func definition() throws -> TaskDefinition { try draft().definition() }

    /// Why the task cannot be added yet, nil when it can. Empty fields say nothing until typed into.
    var problem: String? {
        guard !name.isEmpty, !command.isEmpty else { return nil }
        do {
            _ = try definition()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    var canAdd: Bool {
        !name.isEmpty && !command.isEmpty && problem == nil && (mode != .unisolated || consent)
    }

    /// The next slots of the schedule being typed, empty when it is not valid yet.
    func upcoming(after date: Date = Date(), count: Int = 3) -> [Date] {
        guard let schedule = scheduleOnly else { return [] }
        var slots: [Date] = []
        var cursor = date
        while slots.count < count, let next = schedule.nextRun(after: cursor) {
            slots.append(next)
            cursor = next
        }
        return slots
    }

    private var scheduleOnly: TaskSchedule? {
        var probe = draft()
        probe.name = "preview"
        probe.run = "true"
        // An invalid schedule has no preview; `problem` says why.
        return (try? probe.definition())?.schedule
    }
}
