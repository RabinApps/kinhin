import KinhinKit
import SwiftUI

/// The Tasks page (`design/exports/tasks.png`): the list, and one task's page when a row is selected. It re-reads the
/// scheduler's files every few seconds while it is on screen.
struct TasksView: View {
    @Bindable var model: TasksModel

    var body: some View {
        Group {
            if let row = model.selectedRow {
                TaskDetailView(model: model, row: row)
            } else {
                list
            }
        }
        .task {
            while !Task.isCancelled {
                await model.reload()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .sheet(item: $model.form) { form in
            NewTaskSheet(
                form: form, add: { Task { await model.addTask() } },
                chooseSource: { Task { await model.chooseSource(for: form) } },
                check: { Task { await model.check(form: form) } }, cancel: { model.form = nil })
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Tasks").typeStyle(.display).accessibilityAddTraits(.isHeader)
                    HintText("Cron jobs and one-off tasks, each run on its own.")
                }
                Spacer(minLength: Spacing.md)
                if model.daemonRunning {
                    Button("New Task…") { model.newTask() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("tasks-new")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Spacing.md)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var content: some View {
        if let error = model.configError {
            Banner(verbatim: error, kind: .error).action("Open config.yaml") { model.onOpenConfig() }
        }
        if let error = model.actionError { Banner(verbatim: error, kind: .error) }
        if !model.hasLoaded {
            ProgressView().controlSize(.small)
        } else if !model.daemonRunning {
            Banner(
                "The kinhin daemon isn't running, so no scheduled task will start. Missed runs follow each task's missed setting when it returns.",
                kind: .error
            )
            .action("Open Daemon Settings") { model.onOpenDaemonSettings() }
            Card(layout: .fill) { HintText("Tasks are read-only until the daemon is back.") }
        } else if model.rows.isEmpty {
            if model.configError == nil { empty }
        } else {
            if let run = model.missedRun { missedBanner(run) }
            stats
            table
        }
    }

    private var empty: some View {
        Card(title: "No tasks yet", layout: .fill) {
            HintText(
                "Schedule a script or command. Each run gets a fresh VM or a sandbox with its own folder, deleted afterwards, except the artifacts you keep."
            )
            Button("New Task…") { model.newTask() }.buttonStyle(.borderedProminent)
        }
    }

    private func missedBanner(_ run: TaskRunRecord) -> some View {
        let text =
            run.trigger == .catchUp
            ? String(
                localized: "A scheduled run was missed. \(run.task) ran once to catch up.", bundle: .l10n,
                comment: "Tasks page banner; %@ is a task name")
            : String(
                localized: "\(run.task) missed a scheduled run while kinhin was not running.", bundle: .l10n,
                comment: "Tasks page banner; %@ is a task name")
        return Banner(verbatim: text, kind: .info).action("See run") {
            model.select(run.task)
            model.show(run: run.id)
        }
    }

    // MARK: - Stats

    private var stats: some View {
        let stats = model.stats
        let (done, active) = (stats.succeeded, stats.running)
        return HStack(alignment: .top, spacing: Spacing.md) {
            stat(
                Text("Next run"), value: stats.nextRun.map { AppFormat.relative($0) } ?? "—",
                detail: stats.nextTask ?? "—")
            stat(
                Text("Last 24 hours"),
                value: String(
                    localized: "\(done) succeeded", bundle: .l10n,
                    comment: "Tasks page tile; plural by run count"),
                detail: String(
                    localized: "\(stats.failed) failed · \(stats.missed) missed", bundle: .l10n,
                    comment: "Tasks page tile; counts of failed and missed runs"))
            stat(
                Text("Running now"),
                value: String(
                    localized: "\(active) tasks", bundle: .l10n,
                    comment: "Tasks page tile; plural by task count"),
                detail: String(
                    localized:
                        "\(stats.runningSandboxed) sandboxed · \(stats.runningInVM) in a VM · \(stats.runningUnisolated) unisolated",
                    bundle: .l10n, comment: "Tasks page tile; counts of running tasks by isolation"))
        }
    }

    private func stat(_ title: Text, value: String, detail: String) -> some View {
        Card(layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                title.typeStyle(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                Text(verbatim: value).typeStyle(.display).lineLimit(1).minimumScaleFactor(0.7)
                HintText(verbatim: detail)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Table

    private var table: some View {
        Card(
            title: "All tasks", subtitle: "CI jobs stay on Fleet. These are runs kinhin starts itself.",
            layout: .fill,
            trailing: { Button("Refresh") { Task { await model.reload() } }.controlSize(.small) },
            content: {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(model.rows) { TaskRowView(model: model, row: $0) }
                    ForEach(model.rows.filter { [.unisolated, .unavailable].contains($0.task.runMode) }) {
                        warning($0.task)
                    }
                }
            })
    }

    private func warning(_ task: TaskDefinition) -> some View {
        let text =
            task.runMode == .unisolated
            ? String(
                localized: "\(task.name) is unisolated: it runs as your user with no sandbox.", bundle: .l10n,
                comment: "Tasks page warning; %@ is a task name")
            : String(
                localized:
                    "\(task.name) can't run: tasks can't run in Docker. Set runtime to tart, container or sandboxed in config.yaml.",
                bundle: .l10n, comment: "Tasks page warning; %@ is a task name; the setting stays verbatim")
        return StatusText(verbatim: text, style: .warn)
    }
}

/// One task: name and schedule (opens its page), isolation, next and last run, the switch and Run now.
struct TaskRowView: View {
    let model: TasksModel
    let row: TasksModel.Row

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Button {
                model.select(row.id)
            } label: {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: row.task.name).typeStyle(.emphasis)
                    HintText(verbatim: TaskText.schedule(row.task.schedule))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("task-row-\(row.id)")
            IsolationBadge(mode: row.task.runMode).frame(width: 96, alignment: .leading)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HintText(verbatim: row.nextRun.map { AppFormat.relative($0) } ?? "—")
            }
            .frame(width: 84, alignment: .leading)
            Chip(verbatim: TaskText.status(row.last?.status), tone: TaskText.tone(row.last?.status))
                .frame(width: 88, alignment: .leading)
            Toggle(isOn: Binding(get: { row.enabled }, set: { on in Task { await model.setEnabled(row.id, on) } })) {
                Text("Scheduled")
            }
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityLabel("Schedule \(row.task.name)")
            Button("Run now") { Task { await model.runNow(row.id) } }
                .controlSize(.small)
                .disabled(row.task.runMode == .unavailable)
                .accessibilityLabel("Run \(row.task.name) now")
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
        .opacity(row.enabled ? 1 : 0.6)
    }
}
