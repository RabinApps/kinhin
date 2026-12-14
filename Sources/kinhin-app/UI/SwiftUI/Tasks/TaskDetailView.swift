import KinhinKit
import SwiftUI

/// One task: its last failure, run history, the shown run's log and artifacts, and its settings (read-only: they are
/// edited in config.yaml).
struct TaskDetailView: View {
    let model: TasksModel
    let row: TasksModel.Row

    private var task: TaskDefinition { row.task }
    private var canRun: Bool { model.daemonRunning && task.runMode != .unavailable }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if let error = model.actionError { Banner(verbatim: error, kind: .error) }
                    failureBanner
                    checkCard
                    history
                    if let run = model.shownRun { log(run) }
                    if !model.detail.artifacts.isEmpty { artifacts }
                    settings
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Spacing.md)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Button("‹ All tasks") { model.select(nil) }
                .buttonStyle(.link)
                .accessibilityIdentifier("tasks-back")
            HStack(spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(verbatim: task.name).typeStyle(.display).accessibilityAddTraits(.isHeader)
                    HintText(verbatim: headerDetail)
                }
                Spacer(minLength: Spacing.md)
                IsolationBadge(mode: task.runMode)
                Toggle(
                    isOn: Binding(get: { row.enabled }, set: { on in Task { await model.setEnabled(row.id, on) } })
                ) {
                    Text("Scheduled")
                }
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(!model.daemonRunning)
                Button("Run now") { Task { await model.runNow(row.id) } }.disabled(!canRun)
            }
        }
    }

    private var headerDetail: String {
        let schedule = TaskText.schedule(task.schedule)
        guard let next = row.nextRun else { return schedule }
        let when = AppFormat.relative(next)
        return String(
            localized: "\(schedule) · next run \(when)", bundle: .l10n,
            comment: "Task page subtitle: the schedule, then a relative time")
    }

    @ViewBuilder
    private var failureBanner: some View {
        if let run = model.detail.runs.first, run.status == .failed || run.status == .timedOut {
            let banner = Banner(verbatim: run.message ?? TaskText.status(run.status), kind: .error)
            if canRun {
                banner.action("Retry") { Task { await model.runNow(row.id) } }
            } else {
                banner
            }
        }
    }

    // MARK: - Check

    /// Runs the task once to prove its runner has the tools it needs. The check's own run joins the history below.
    private var checkCard: some View {
        Card(
            title: "Check",
            subtitle:
                "Runs the task once on its runner and lists the tools it finds. It is a real run, with no retries.",
            layout: .fill,
            trailing: {
                Button("Check") { Task { await model.checkSelected() } }
                    .controlSize(.small)
                    .disabled(model.isChecking || task.runMode == .unavailable)
                    .accessibilityIdentifier("task-check")
            },
            content: {
                if model.isChecking {
                    HStack(spacing: Spacing.sm) {
                        ProgressView().controlSize(.small)
                        StatusText(text: "Checking on the runner…")
                    }
                } else if let error = model.checkError {
                    StatusText(verbatim: error, style: .error).textSelection(.enabled)
                } else if let report = model.detailCheck {
                    checkReport(report)
                } else {
                    HintText(
                        "Not checked yet. A check starts the task's VM, container or sandbox once and runs the command as written."
                    )
                }
            })
    }

    private func checkReport(_ report: TaskCheckReport) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                Chip(verbatim: report.summary, tone: report.succeeded ? .ok : .error)
                Spacer(minLength: 0)
                HintText(verbatim: report.checkedAt.formatted(date: .abbreviated, time: .shortened))
            }
            ForEach(report.tools) { tool in
                InsetRow(
                    content: { RowLabel(verbatim: tool.command) },
                    trailing: {
                        HStack(spacing: Spacing.sm) {
                            if let version = tool.version {
                                Text(verbatim: version).typeStyle(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Chip(verbatim: tool.state.rawValue, tone: checkTone(tool.state))
                        }
                    })
            }
            if !report.succeeded, !report.logTail.isEmpty {
                Text(verbatim: report.logTail)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Spacing.sm)
                    .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
            }
        }
    }

    private func checkTone(_ state: TaskCheckReport.ToolState) -> Chip.Tone {
        switch state {
        case .found: return .ok
        case .missing: return .error
        case .unknown: return .warn
        }
    }

    private var history: some View {
        Card(title: "Run history", subtitle: "The last 50 runs, with their logs and artifacts.", layout: .fill) {
            if model.detail.runs.isEmpty {
                StatusText(text: "No runs yet.")
            } else {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ForEach(model.detail.runs.prefix(10)) { historyRow($0) }
                }
            }
        }
    }

    private func historyRow(_ run: TaskRunRecord) -> some View {
        Button {
            model.show(run: run.id)
        } label: {
            HStack(spacing: Spacing.sm) {
                Text(verbatim: run.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .typeStyle(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Chip(verbatim: TaskText.trigger(run.trigger))
                    .frame(width: 140, alignment: .leading)
                HintText(verbatim: run.duration.map { AppFormat.duration($0) } ?? "—")
                    .frame(width: 70, alignment: .leading)
                HintText(verbatim: run.exitCode.map { String($0) } ?? "—")
                    .frame(width: 36, alignment: .leading)
                Chip(verbatim: TaskText.status(run.status), tone: TaskText.tone(run.status))
                    .frame(width: 90, alignment: .leading)
            }
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .background(
                RoundedRectangle(cornerRadius: Radius.md)
                    .fill(run.id == model.shownRun?.id ? Palette.accent.opacity(0.1) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(run.id == model.shownRun?.id ? .isSelected : [])
    }

    private func log(_ run: TaskRunRecord) -> some View {
        Card(
            title: Text("Log"), layout: .fill,
            trailing: {
                Chip(verbatim: TaskText.status(run.status), tone: TaskText.tone(run.status))
            },
            content: {
                if model.detail.log.isEmpty {
                    StatusText(
                        verbatim: run.message
                            ?? String(
                                localized: "No output.", bundle: .l10n, comment: "A task run that printed nothing"))
                } else {
                    Text(verbatim: model.detail.log)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if model.detail.logTruncated { HintText("Output shows the newest 500 lines.") }
            })
    }

    private var artifacts: some View {
        Card(title: "Artifacts", subtitle: "Copied out before the run's folder was deleted.", layout: .fill) {
            VStack(spacing: Spacing.sm) {
                ForEach(model.detail.artifacts) { artifact in
                    InsetRow(
                        content: { Text(verbatim: artifact.path).typeStyle(.body).textSelection(.enabled) },
                        trailing: { HintText(verbatim: artifact.bytes.map { AppFormat.bytes($0) } ?? "—") })
                }
            }
        }
    }

    // MARK: - Settings

    private var settings: some View {
        Card(
            title: "Settings", subtitle: "Edit them in config.yaml. Changes apply to the next run.", layout: .fill,
            trailing: { Button("Open config.yaml") { model.onOpenConfig() }.controlSize(.small) },
            content: {
                VStack(spacing: Spacing.sm) {
                    setting(Text("Schedule"), TaskText.schedule(task.schedule))
                    setting(Text("Command"), task.run)
                    InsetRow(
                        content: { isolationLabel },
                        trailing: { IsolationBadge(mode: task.runMode) })
                    setting(Text("When a run overlaps"), TaskText.concurrency(task.concurrency))
                    setting(Text("When missed"), TaskText.missed(task.missed))
                    setting(Text("Timeout"), TaskDuration.format(task.timeout))
                    if task.runMode == .sandboxed { setting(Text("Network"), network) }
                    if !task.artifacts.isEmpty {
                        setting(Text("Keep artifacts"), task.artifacts.formatted(.list(type: .and)))
                    }
                }
            })
    }

    private var isolationLabel: RowLabel {
        if task.runMode == .virtualMachine {
            return task.runtime == .container
                ? RowLabel("Isolation", detail: "A fresh Apple container per run, deleted afterwards")
                : RowLabel("Isolation", detail: "A fresh Tart VM per run, deleted afterwards")
        }
        guard task.runMode == .sandboxed else { return RowLabel("Isolation") }
        return RowLabel(
            "Isolation",
            detail: "Profile: \(task.profile.rawValue) · own HOME, temp and work folders")
    }

    private var network: String {
        var hosts = task.profile == .node ? ["registry.npmjs.org"] : []
        hosts += task.network.filter { !hosts.contains($0) }
        guard !hosts.isEmpty else {
            return String(localized: "No network", bundle: .l10n, comment: "A sandboxed task with no allowed hosts")
        }
        return hosts.formatted(.list(type: .and))
    }

    private func setting(_ title: Text, _ value: String) -> some View {
        InsetRow(
            content: { title.typeStyle(.body).fontWeight(.medium) },
            trailing: {
                Text(verbatim: value).typeStyle(.body).foregroundStyle(.secondary).textSelection(.enabled)
                    .multilineTextAlignment(.trailing)
            })
    }
}
