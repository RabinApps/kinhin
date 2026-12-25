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

    struct EnvRow: Identifiable, Equatable {
        var id = UUID()
        var name = ""
        var value = ""
    }

    struct SecretRow: Identifiable, Equatable {
        var id = UUID()
        var name = ""
        var item = ""
        /// The value typed for the Keychain. It stays in this sheet and is never part of `TaskDraft` or the config.
        var value = ""
        /// Also export the value as `$NAME` in the run's environment (`env: true`), for programs that read it there.
        var env = false
    }

    private struct InvalidInput: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
    }

    var name = ""
    var command = ""
    var repeats = Repeat.cron
    var cron = "0 2 * * *"
    var timeZone = TimeZone.current.identifier
    var every = "6h"
    var concurrency = TaskConcurrency.forbid
    var missed = TaskMissedPolicy.skip
    /// The modes the sheet offers. Defaults to what a task that names no runtime gets in config.yaml.
    var mode = TaskRunMode.virtualMachine {
        didSet {
            // A row ticked under another mode would make the task invalid.
            guard !allowsEnvSecrets else { return }
            for index in secretRows.indices { secretRows[index].env = false }
        }
    }
    /// Whether the chosen mode permits a secret as an environment variable.
    var allowsEnvSecrets: Bool { isolation.allowsEnvSecrets }
    /// What the chosen mode is saved as. A Mac runs Docker tasks only under `shared`, because all its containers share
    /// one kernel.
    private var isolation: TaskIsolation {
        switch mode {
        case .virtualMachine, .sandboxed, .unavailable: return .strict
        case .dockerContainer: return .shared
        case .unisolated: return .none
        }
    }
    /// The runtime a VM task uses, `.tart` or `.container`. The other modes decide their own.
    var runtime = TaskRuntimeKind.tart
    var image = ""
    var profile = SandboxProfile.generic
    var network = ""
    /// `inspect_tls:`; it needs a host to inspect, see `canInspectTLS`.
    var inspectTLS = false
    /// The node profile brings its registry, so it has a host without one typed.
    var canInspectTLS: Bool { profile == .node || !Self.hosts(network).isEmpty }
    /// Plain variables, one row per `NAME=VALUE` entry.
    var envRows: [EnvRow] = [EnvRow()]
    /// Secrets, one row per `NAME` -> Keychain item entry; `value` is saved to the Keychain, not the config.
    var secretRows: [SecretRow] = [SecretRow()]
    /// Bumped after the model saves a typed secret, so the row's stored/missing status refreshes.
    var secretRevision = 0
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

    // MARK: - Rows

    func addEnvRow() { envRows.append(EnvRow()) }

    func removeEnvRow(_ id: UUID) { envRows.removeAll { $0.id == id } }

    func addSecretRow() { secretRows.append(SecretRow()) }

    func removeSecretRow(_ id: UUID) { secretRows.removeAll { $0.id == id } }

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
            switch analysis.runtime {
            case .sandboxed: mode = .sandboxed
            case .docker: mode = .dockerContainer
            case .tart, .container:
                mode = .virtualMachine
                runtime = analysis.runtime
            }
        }
        image = analysis.image ?? ""
        profile = analysis.profile
        network = analysis.network.joined(separator: ", ")
        timeoutMinutes = max(1, Int(analysis.timeout / 60))
        checkedDraft = nil
        result = nil
        checkError = nil
        analysisError = nil
    }

    // MARK: - Gallery template

    /// The gallery template this form was started from, and the values of its inputs. Editing an input rebuilds the
    /// fields from the template; the fields stay editable in between.
    var template: TaskTemplate?
    var templateValues: [String: String] = [:]

    /// Starts the form from a gallery template with its defaults, or with `values` where given.
    func applyTemplate(_ template: TaskTemplate, values: [String: String] = [:], name: String? = nil) {
        self.template = template
        templateValues = template.values(overriding: values)
        fillFromTemplate()
        self.name = name ?? template.draft(templateValues).name
    }

    /// Rebuilds the fields from the template and its current values. The name is kept: the user may have changed it.
    func fillFromTemplate() {
        guard let template else { return }
        let draft = template.draft(templateValues)
        command = draft.run
        if let cron = draft.cron {
            repeats = .cron
            self.cron = cron
        } else if let every = draft.every {
            repeats = .every
            self.every = every
        } else {
            repeats = .manual
        }
        if draft.runtime == TaskRuntimeKind.sandboxed.rawValue {
            mode = .sandboxed
            profile = SandboxProfile(rawValue: draft.profile ?? "") ?? .generic
        } else {
            mode = .virtualMachine
            runtime = TaskRuntimeKind(rawValue: draft.runtime ?? "") ?? .tart
        }
        network = draft.network.joined(separator: ", ")
        inspectTLS = draft.inspectTLS ?? false
        envRows = draft.env.sorted { $0.key < $1.key }.map { EnvRow(name: $0.key, value: $0.value) }
        if envRows.isEmpty { envRows = [EnvRow()] }
        secretRows = draft.secrets.sorted { $0.key < $1.key }.map {
            SecretRow(name: $0.key, item: $0.value.keychain, env: $0.value.env)
        }
        if secretRows.isEmpty { secretRows = [SecretRow()] }
        if let minutes = draft.timeout.flatMap({ Int($0.dropLast()) }), draft.timeout?.hasSuffix("m") == true {
            timeoutMinutes = minutes
        }
        checkedDraft = nil
        result = nil
        checkError = nil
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
        case .unisolated: draft.isolation = isolation.rawValue
        // `strict` runs sandboxed only when the runtime says so; without a runtime it gets a fresh VM.
        case .sandboxed:
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            if profile != .generic { draft.profile = profile.rawValue }
            draft.network = Self.hosts(network)
            if inspectTLS && canInspectTLS { draft.inspectTLS = true }
        case .virtualMachine:
            draft.runtime = runtime.rawValue
            draft.image = trimmedImage
        case .dockerContainer:
            draft.runtime = TaskRuntimeKind.docker.rawValue
            draft.isolation = isolation.rawValue
            draft.image = trimmedImage
        case .unavailable:
            break  // not offered by the sheet
        }
        draft.env = Self.env(envRows)
        draft.secrets = Self.secrets(secretRows)
        draft.timeout = "\(timeoutMinutes)m"
        draft.retries = retries
        draft.concurrency = concurrency.rawValue
        draft.missed = missed.rawValue
        return draft
    }

    private var trimmedImage: String? {
        let trimmed = image.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Host names typed as `a, b` or `a b`.
    static func hosts(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0.isWhitespace }).map(String.init).filter { !$0.isEmpty }
    }

    /// Plain variables from their rows; an empty row is ignored.
    static func env(_ rows: [EnvRow]) -> [String: String] {
        var result: [String: String] = [:]
        for row in rows {
            let key = row.name.trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            result[key] = row.value
        }
        return result
    }

    /// Secret references from their rows: variable name -> Keychain item and delivery. The typed values never go in
    /// here.
    static func secrets(_ rows: [SecretRow]) -> [String: TaskSecret] {
        var result: [String: TaskSecret] = [:]
        for row in rows {
            let key = row.name.trimmingCharacters(in: .whitespaces)
            let item = row.item.trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !item.isEmpty else { continue }
            result[key] = TaskSecret(keychain: item, env: row.env)
        }
        return result
    }

    /// Why a row cannot become an env or secret entry yet, nil when every started row is complete.
    private var credentialsProblem: String? {
        for row in envRows {
            let key = row.name.trimmingCharacters(in: .whitespaces)
            if key.isEmpty && row.value.isEmpty { continue }
            if key.isEmpty {
                return String(
                    localized: "Each environment variable needs a name.", bundle: .l10n,
                    comment: "New task form: a value was entered without a variable name")
            }
        }
        for row in secretRows {
            let key = row.name.trimmingCharacters(in: .whitespaces)
            let item = row.item.trimmingCharacters(in: .whitespaces)
            if key.isEmpty && item.isEmpty && row.value.isEmpty { continue }
            if key.isEmpty || item.isEmpty {
                return String(
                    localized: "Each secret needs a name and a Keychain item.", bundle: .l10n,
                    comment: "New task form: a secret row is missing its variable name or Keychain item")
            }
        }
        return nil
    }

    func definition() throws -> TaskDefinition {
        if let credentialsProblem { throw InvalidInput(reason: credentialsProblem) }
        return try draft().definition()
    }

    /// Why the task cannot be added yet, nil when it can. Empty fields say nothing until typed into.
    var problem: String? {
        guard !name.isEmpty, !command.isEmpty else { return nil }
        do {
            _ = try definition()
            return nil
        } catch {
            return TaskErrorText.message(for: error)
        }
    }

    var canAdd: Bool {
        !name.isEmpty && !command.isEmpty && problem == nil && (mode != .unisolated || consent)
            && template?.problem(templateValues) == nil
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
