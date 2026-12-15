import Foundation
import KinhinKit
import Observation

/// What is typed into the New Task sheet, validated by the same rules as a `tasks:` entry (`TaskDraft`). A chosen file
/// or folder fills the fields in through `apply(_:)`; every one of them stays editable, and the check runs whatever the
/// fields currently say.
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
    /// The runtime a VM task uses. The sandbox and unisolated modes decide their own.
    var runtime = TaskRuntimeKind.tart
    var image = ""
    var profile = SandboxProfile.generic
    var network = ""
    /// Plain variables, one `NAME=VALUE` per line.
    var envText = ""
    /// Secrets, one `NAME=ITEM` per line (file name -> Keychain item).
    var secretsText = ""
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

    // MARK: - Source and check

    /// The file or folder the fields were built from, when one was picked.
    private(set) var sourceURL: URL?
    /// What the analyzer proposes: its tools and warnings stay on screen next to the fields.
    private(set) var analysis: TaskAnalysis?
    private(set) var isAnalyzing = false
    var analysisError: String?
    /// The report of the last check, and the draft it ran. The sheet reads `checkReport`, which hides the report as
    /// soon as a field changes: a result for one command must never stand next to another.
    private var checkedDraft: TaskDraft?
    private var result: TaskCheckReport?
    var checkReport: TaskCheckReport? { checkedDraft == draft() ? result : nil }
    private(set) var isChecking = false
    var checkError: String?

    /// Fills the fields from an analysis. The name is only replaced while it is still the analyzer's own suggestion
    /// (or empty), so a name the user typed survives a second pick.
    func apply(_ analysis: TaskAnalysis) {
        let previousName = self.analysis?.name
        self.analysis = analysis
        sourceURL = URL(fileURLWithPath: analysis.source)
        if name.isEmpty || name == previousName { name = analysis.name }
        command = analysis.run
        switch analysis.isolation {
        case .none: mode = .unisolated
        case .strict, .shared:
            mode = analysis.runtime == .sandboxed ? .sandboxed : .virtualMachine
        }
        if analysis.runtime != .sandboxed { runtime = analysis.runtime }
        image = analysis.image ?? ""
        profile = analysis.profile
        network = analysis.network.joined(separator: ", ")
        timeoutMinutes = max(1, Int(analysis.timeout / 60))
        checkedDraft = nil
        result = nil
        checkError = nil
        analysisError = nil
    }

    func analysisStarted(_ url: URL) {
        sourceURL = url
        isAnalyzing = true
        analysisError = nil
    }

    func analysisFinished() { isAnalyzing = false }

    func checkStarted() {
        isChecking = true
        checkError = nil
        // A field edited while the check runs leaves the report hidden when it lands.
        checkedDraft = draft()
    }

    func checkFinished(_ report: TaskCheckReport?, error: String?) {
        isChecking = false
        result = report
        if report == nil { checkedDraft = nil }
        checkError = error
    }

    // MARK: - Validation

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
        case .sandboxed:
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            if profile != .generic { draft.profile = profile.rawValue }
            draft.network = Self.hosts(network)
            draft.env = Self.env(envText)
            draft.secrets = Self.secrets(secretsText)
        case .virtualMachine:
            draft.runtime = runtime.rawValue
            let trimmed = image.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { draft.image = trimmed }
        case .unavailable:
            break
        }
        draft.timeout = "\(timeoutMinutes)m"
        draft.retries = retries
        draft.concurrency = concurrency.rawValue
        draft.missed = missed.rawValue
        return draft
    }

    /// Host names typed as `a, b` or `a b`.
    static func hosts(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0.isWhitespace }).map(String.init).filter { !$0.isEmpty }
    }

    /// Plain variables, one `NAME=VALUE` per line.
    static func env(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: eq)...])
            if !key.isEmpty { result[key] = value }
        }
        return result
    }

    /// Secrets, one `NAME=ITEM` per line.
    static func secrets(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let item = String(trimmed[trimmed.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if !key.isEmpty, !item.isEmpty { result[key] = item }
        }
        return result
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

    // MARK: - Schedule preview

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
