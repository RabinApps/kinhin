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
        var runningUnisolated = 0
        var running: Int { runningSandboxed + runningInVM + runningUnisolated }
    }

    static let logLineLimit = 500

    @ObservationIgnored var configURL = Paths.config
    @ObservationIgnored var store = TaskStore()
    @ObservationIgnored var daemonProbe: @Sendable () -> Bool = { RPCClient.isDaemonAlive() }
    @ObservationIgnored var now: () -> Date = { Date() }
    @ObservationIgnored var onOpenDaemonSettings: () -> Void = {}
    @ObservationIgnored var onOpenConfig: () -> Void = {}
    @ObservationIgnored var sandboxUserProbe: @Sendable () async throws -> SandboxUserReadiness = {
        try await SandboxUserReadiness.probe()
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
            actionError = error.localizedDescription
        }
        await reload()
    }

    func setEnabled(_ task: String, _ enabled: Bool) async {
        actionError = nil
        do {
            try await store.setEnabled(task, enabled)
        } catch {
            actionError = error.localizedDescription
        }
        await reload()
    }

    // MARK: - New task

    func newTask() {
        let form = NewTaskForm()
        form.sandboxUserProbe = sandboxUserProbe
        self.form = form
    }

    /// Writes the sheet's task to the config; the sheet stays up with the reason when it is refused.
    func addTask() async {
        guard let form else { return }
        do {
            try TasksConfigEditor.add(try form.definition(), to: configURL)
        } catch {
            form.saveError = error.localizedDescription
            return
        }
        self.form = nil
        await reload()
    }
}
