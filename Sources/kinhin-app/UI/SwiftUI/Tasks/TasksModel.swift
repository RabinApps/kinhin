import AppKit
import Foundation
import KinhinKit
import Observation

/// State behind the Tasks page: the `tasks:` list joined with what the daemon's scheduler keeps in `TaskStore`.
/// Only the daemon runs the scheduler, so every action that needs it is off while it is down.
@MainActor
@Observable
final class TasksModel {
    struct Row: Identifiable, Equatable {
        let task: TaskDefinition
        var enabled: Bool
        var nextRun: Date?
        var last: TaskRunRecord?
        var id: String { task.name }
    }

    /// What the selected task's page shows.
    struct Detail: Equatable {
        var runs: [TaskRunRecord] = []
        var shownRunID: String?
        var log = ""
        var logTruncated = false
        var artifacts: [Artifact] = []
    }

    struct Artifact: Identifiable, Equatable {
        let path: String
        let bytes: Int64?
        var id: String { path }
    }

    struct Stats: Equatable {
        var nextRun: Date?
        var nextTask: String?
        var succeeded = 0
        var failed = 0
        var missed = 0
        var runningSandboxed = 0
        var runningInVM = 0
        var runningInDocker = 0
        var runningUnisolated = 0
        var running: Int { runningSandboxed + runningInVM + runningInDocker + runningUnisolated }
    }

    static let logLineLimit = 500

    @ObservationIgnored var configURL = Paths.config
    @ObservationIgnored var store = TaskStore()
    @ObservationIgnored var daemonProbe: @Sendable () -> Bool = { RPCClient.isDaemonAlive() }
    @ObservationIgnored var now: () -> Date = { Date() }
    @ObservationIgnored var onOpenDaemonSettings: () -> Void = {}
    @ObservationIgnored var onOpenConfig: () -> Void = {}
    /// Pick the file or folder a task is built from. Tests inject a stub; the app uses `NSOpenPanel`.
    @ObservationIgnored var pickSource: () async -> URL? = { @MainActor in
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
    /// Analyze a file or folder. Injectable so the sheet's tests never read a real checkout.
    @ObservationIgnored var analyze: @Sendable (URL) async throws -> TaskAnalysis = { url in
        try await TaskAnalyzer.live().analyze(TaskSource.inspect(url))
    }
    /// Run a task once on its runner. Injectable so a test never starts a VM.
    @ObservationIgnored var check: @Sendable (TaskDefinition) async -> TaskCheckReport = { task in
        await TaskCheck.live().run(task)
    }
    /// Whether the sandbox users are installed, for the sheet's Sandboxed hint.
    @ObservationIgnored var sandboxUserProbe: @Sendable () async throws -> SandboxUserReadiness = {
        try await SandboxUserReadiness.probe()
    }
    /// Save a typed secret value to the Keychain. Injectable so tests never touch the login Keychain.
    @ObservationIgnored var saveSecret: @Sendable (_ value: String, _ item: String) throws -> Void = { value, item in
        try KeychainTaskSecrets.save(value, item: item)
    }
    /// Whether a Keychain item already holds a secret. Injectable for the same reason.
    @ObservationIgnored var secretExists: @Sendable (_ item: String) throws -> Bool = { item in
        try KeychainTaskSecrets().secret(item: item) != nil
    }

    private(set) var rows: [Row] = []
    private(set) var stats = Stats()
    /// The newest run of the last day that was missed or caught up.
    private(set) var missedRun: TaskRunRecord?
    private(set) var hasLoaded = false
    private(set) var daemonRunning = true
    private(set) var configError: String?
    var actionError: String?
    private(set) var selected: String?
    private(set) var detail = Detail()
    /// The New Task sheet, while it is up.
    var form: NewTaskForm?
    /// The check of the task on screen, and whether one is running.
    private(set) var detailCheck: TaskCheckReport?
    private(set) var isChecking = false
    var checkError: String?

    var selectedRow: Row? { rows.first { $0.id == selected } }

    // MARK: - Loading

    func reload() async {
        let probe = daemonProbe
        let alive = await Task.detached { probe() }.value
        var tasks: [TaskDefinition] = []
        do {
            if FileManager.default.fileExists(atPath: configURL.path) {
                tasks = try ConfigLoader.load(from: configURL).tasks
            }
            configError = nil
        } catch {
            configError = error.localizedDescription
        }
        let states = await store.scheduleStates()
        let disabled = await store.disabledTasks()
        var loaded: [Row] = []
        var stats = Stats()
        var missed: TaskRunRecord?
        let dayAgo = now().addingTimeInterval(-86_400)
        for task in tasks {
            let history = await store.history(of: task.name)
            let enabled = !disabled.contains(task.name)
            let next = enabled && task.schedule != nil ? states[task.name]?.nextRun : nil
            loaded.append(Row(task: task, enabled: enabled, nextRun: next, last: history.first))
            if let next, stats.nextRun.map({ next < $0 }) ?? true {
                stats.nextRun = next
                stats.nextTask = task.name
            }
            for run in history {
                if run.status == .running, alive {
                    switch task.runMode {
                    case .unisolated: stats.runningUnisolated += 1
                    case .virtualMachine: stats.runningInVM += 1
                    case .dockerContainer: stats.runningInDocker += 1
                    case .sandboxed, .unavailable: stats.runningSandboxed += 1
                    }
                }
                guard run.startedAt >= dayAgo else { continue }
                if run.status == .succeeded { stats.succeeded += 1 }
                if run.status == .failed || run.status == .timedOut { stats.failed += 1 }
                if run.status == .missed { stats.missed += 1 }
                if run.status == .missed || run.trigger == .catchUp,
                    missed.map({ run.startedAt > $0.startedAt }) ?? true
                {
                    missed = run
                }
            }
        }
        daemonRunning = alive
        rows = loaded
        self.stats = stats
        missedRun = missed
        if let selected, !loaded.contains(where: { $0.id == selected }) { self.selected = nil }
        await loadDetail()
        hasLoaded = true
    }

    private func loadDetail() async {
        guard let task = selected else {
            detail = Detail()
            return
        }
        var next = Detail()
        next.runs = await store.history(of: task)
        let shown = next.runs.first { $0.id == detail.shownRunID } ?? next.runs.first
        next.shownRunID = detail.shownRunID.flatMap { id in next.runs.contains { $0.id == id } ? id : nil }
        if let shown {
            let text = await store.log(runID: shown.id) ?? ""
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            next.logTruncated = lines.count > Self.logLineLimit
            next.log = lines.suffix(Self.logLineLimit).joined(separator: "\n")
                .trimmingCharacters(in: .newlines)
            let directory = await store.artifactDirectory(task: task, runID: shown.id)
            next.artifacts = shown.artifacts.map { path in
                let url = directory.appendingPathComponent(path)
                // A size is cosmetic: a file that was moved away just shows none.
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int64
                return Artifact(path: path, bytes: size)
            }
        }
        // The selection may have changed while the store was read.
        if selected == task { detail = next }
    }

    /// The run whose log and artifacts are on screen.
    var shownRun: TaskRunRecord? { detail.runs.first { $0.id == detail.shownRunID } ?? detail.runs.first }

    // MARK: - Actions

    func select(_ task: String?) {
        selected = task
        detail = Detail()
        actionError = nil
        detailCheck = nil
        checkError = nil
        Task { await loadDetail() }
    }

    func show(run id: String) {
        detail.shownRunID = id
        Task { await loadDetail() }
    }

    func runNow(_ task: String) async {
        actionError = nil
        do {
            try await store.enqueueTrigger(task: task)
        } catch {
            actionError = TaskErrorText.message(for: error)
        }
        await reload()
    }

    func setEnabled(_ task: String, _ enabled: Bool) async {
        actionError = nil
        do {
            try await store.setEnabled(task, enabled)
        } catch {
            actionError = TaskErrorText.message(for: error)
        }
        await reload()
    }

    // MARK: - Analyze and check

    /// Picks a file or folder, analyzes it, and fills the sheet's fields in. The sheet stays open with the reason when
    /// the source cannot be read.
    func chooseSource(for form: NewTaskForm) async {
        guard let url = await pickSource() else { return }
        form.analysisStarted(url)
        do {
            form.apply(try await analyze(url))
        } catch {
            form.analysisError = TaskErrorText.message(for: error)
        }
        form.analysisFinished()
    }

    /// Runs the task the sheet describes once on its runner. The task is not saved: a check proves the runner, it does
    /// not add anything to the config.
    func check(form: NewTaskForm) async {
        guard !form.isChecking, !form.isAnalyzing else { return }
        form.checkStarted()
        do {
            let task = try form.definition()
            try prepareSecrets(for: form)
            form.checkFinished(await check(task), error: nil)
        } catch {
            form.checkFinished(nil, error: TaskErrorText.message(for: error))
        }
    }

    /// Saves every typed secret value, and refuses a secret whose Keychain item has neither a value nor a stored item.
    private func prepareSecrets(for form: NewTaskForm) throws {
        for row in form.secretRows {
            let name = row.name.trimmingCharacters(in: .whitespaces)
            let item = row.item.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !item.isEmpty else { continue }
            if row.value.isEmpty, !(try secretExists(item)) {
                throw TaskError.secretMissing(env: name, item: item)
            }
        }
        for index in form.secretRows.indices {
            let row = form.secretRows[index]
            let item = row.item.trimmingCharacters(in: .whitespaces)
            guard !row.name.trimmingCharacters(in: .whitespaces).isEmpty, !item.isEmpty, !row.value.isEmpty else {
                continue
            }
            try saveSecret(row.value, item)
            form.secretRows[index].value = ""
            form.secretRevision += 1
        }
    }

    /// Runs the task on screen once on its runner. A check is a real run, so its record and log join the history.
    func checkSelected() async {
        guard let row = selectedRow, !isChecking else { return }
        isChecking = true
        checkError = nil
        let report = await check(row.task)
        detailCheck = report
        isChecking = false
        await reload()
    }

    // MARK: - New task

    func newTask() {
        let form = NewTaskForm()
        form.sandboxUserProbe = sandboxUserProbe
        self.form = form
    }

    // MARK: - Gallery

    /// Whether the gallery page is shown in place of the task list.
    var galleryOpen = false

    /// Opens the New Task sheet started from the template. A name that a task already has gets a number after it, so
    /// the same template can be added again; the name stays editable in the sheet.
    func customize(_ template: TaskTemplate) {
        galleryOpen = false
        let form = NewTaskForm()
        form.sandboxUserProbe = sandboxUserProbe
        form.applyTemplate(template, name: uniqueName(template.draft().name))
        self.form = form
    }

    private func uniqueName(_ base: String) -> String {
        let taken = Set(rows.map { $0.task.name })
        guard taken.contains(base) else { return base }
        var number = 2
        while taken.contains("\(base)-\(number)") { number += 1 }
        return "\(base)-\(number)"
    }

    /// Writes the sheet's task to the config; the sheet stays up with the reason when it is refused. The config is
    /// validated before typed secret values go to the Keychain.
    func addTask() async {
        guard let form else { return }
        do {
            let task = try form.definition()
            try TasksConfigEditor.validate(task, to: configURL)
            try prepareSecrets(for: form)
            try TasksConfigEditor.add(task, to: configURL)
        } catch {
            form.saveError = TaskErrorText.message(for: error)
            return
        }
        self.form = nil
        await reload()
    }
}
