import KinhinKit
import SwiftUI

/// The New Task sheet (`design/exports/sheets.png`): pick a file or folder, review what the analysis proposes, check it
/// on a runner, then add the task. Every field stays editable, and the check runs what the fields say.
struct NewTaskSheet: View {
    @Bindable var form: NewTaskForm
    let add: () -> Void
    let chooseSource: () -> Void
    let check: () -> Void
    let cancel: () -> Void
    /// The app caps the scroll body so the footer stays visible; captures pass nil to show the whole form.
    var maxBodyHeight: CGFloat? = 620

    var body: some View {
        SheetScaffold(title: "New task", width: 600) {
            ScrollView {
                content
            }
            .frame(maxHeight: maxBodyHeight)
        } footer: {
            SheetConfirmFooter("Add Task", canConfirm: form.canAdd, confirm: add, cancel: cancel)
        }
        .onChange(of: form.draft()) { form.saveError = nil }
        .onChange(of: form.secretRows) { form.saveError = nil }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            if let template = form.template { templateCard(template) }
            source
            if form.isAnalyzing || form.analysisError != nil || form.analysis != nil { analysisCard }
            taskCard
            TaskEnvironmentEditor(form: form)
            TaskSecretsEditor(form: form)
            if let error = form.saveError ?? form.problem {
                StatusText(verbatim: error, style: .error).textSelection(.enabled)
            }
            checkCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Gallery template

    /// The inputs of the gallery template this sheet was started from. Each edit rebuilds the fields below it.
    private func templateCard(_ template: TaskTemplate) -> some View {
        Card(title: Text(verbatim: "From the gallery · \(template.name)"), layout: .fill) {
            HintText(Text(verbatim: template.purpose))
            ForEach(template.inputs) { input in
                field(Text(verbatim: input.label)) {
                    TextField(input.label, text: templateBinding(input.key))
                        .accessibilityIdentifier("task-template-\(input.key)")
                }
            }
            if let problem = template.problem(form.templateValues) {
                StatusText(verbatim: problem, style: .error).textSelection(.enabled)
            }
        }
    }

    private func templateBinding(_ key: String) -> Binding<String> {
        Binding(
            get: { form.templateValues[key] ?? "" },
            set: {
                form.templateValues[key] = $0
                form.fillFromTemplate()
            })
    }

    // MARK: - Source

    /// The picker, the chosen path, and the spinner while the analysis reads it.
    private var source: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.md) {
                Button("Choose a File or Folder…", action: chooseSource)
                    .disabled(form.isAnalyzing || form.isChecking)
                    .accessibilityIdentifier("task-form-source")
                if let url = form.sourceURL {
                    Text(verbatim: url.path)
                        .typeStyle(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
                if form.isAnalyzing { ProgressView().controlSize(.small).accessibilityLabel("Analyzing") }
            }
            HintText(
                "kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner VM sees no folder of this Mac, so a script is copied into the task."
            )
        }
    }

    // MARK: - Analysis

    private var analysisCard: some View {
        Card(title: "From the source", layout: .fill) {
            if form.isAnalyzing {
                HStack(spacing: Spacing.sm) {
                    ProgressView().controlSize(.small)
                    StatusText(text: "Reading the source…")
                }
            } else if let error = form.analysisError {
                StatusText(verbatim: error, style: .error).textSelection(.enabled)
            } else if let analysis = form.analysis {
                if !analysis.languages.isEmpty {
                    InsetRow(
                        content: { RowLabel("Language") },
                        trailing: {
                            Text(verbatim: analysis.languages.formatted(.list(type: .and)))
                                .typeStyle(.caption).foregroundStyle(.secondary)
                        })
                }
                ForEach(analysis.tools) { tool in
                    InsetRow(
                        content: {
                            RowLabel(
                                verbatim: tool.command,
                                detail: tool.spec.map { "\($0) · \(TaskAnalysisText.source(tool.sourceKind))" }
                                    ?? TaskAnalysisText.source(tool.sourceKind))
                        },
                        trailing: {
                            if let verify = tool.verify {
                                Text(verbatim: verify).typeStyle(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        })
                }
                if analysis.tools.isEmpty {
                    HintText("No tool was detected; the command below is a starting point.")
                }
                ForEach(analysis.warningReasons, id: \.self) { warning in
                    StatusText(verbatim: TaskAnalysisText.warning(warning), style: .warn).textSelection(.enabled)
                }
            }
        }
    }

    // MARK: - Task fields

    private var taskCard: some View {
        Card(title: "Task", layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                fields
                HStack(alignment: .top, spacing: Spacing.xl) {
                    StepperRow("Timeout (min)", value: $form.timeoutMinutes, in: 1...10_080)
                    StepperRow("Retries", value: $form.retries, in: 0...TaskDefinition.maxRetries)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    @ViewBuilder
    private var fields: some View {
        field(Text("Name")) {
            TextField("Name", text: $form.name).accessibilityIdentifier("task-form-name")
        }
        field(Text("Command or script")) {
            TextField("Command or script", text: $form.command, axis: .vertical)
                .lineLimit(3...8)
                .font(.system(.callout, design: .monospaced))
                .accessibilityIdentifier("task-form-command")
        }
        schedule
        policies
        isolation
    }

    private func field(_ label: Text, @ViewBuilder _ control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            label.typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
            control().labelsHidden()
        }
    }

    @ViewBuilder
    private var schedule: some View {
        field(Text("Repeat")) {
            Picker("Repeat", selection: $form.repeats) {
                Text("Cron").tag(NewTaskForm.Repeat.cron)
                Text("Every").tag(NewTaskForm.Repeat.every)
                Text("By hand").tag(NewTaskForm.Repeat.manual)
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
        switch form.repeats {
        case .cron:
            HStack(alignment: .top, spacing: Spacing.md) {
                field(Text("Cron expression")) { TextField("Cron expression", text: $form.cron) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                field(Text("Time zone")) {
                    Picker("Time zone", selection: $form.timeZone) {
                        ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text(verbatim: $0).tag($0) }
                        if !TimeZone.knownTimeZoneIdentifiers.contains(form.timeZone) {
                            Text(verbatim: form.timeZone).tag(form.timeZone)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .every:
            field(Text("Interval (for example 30m or 6h)")) { TextField("Interval", text: $form.every) }
        case .manual:
            EmptyView()
        }
        let slots = form.upcoming()
        if !slots.isEmpty {
            let list = slots.map { $0.formatted(date: .abbreviated, time: .shortened) }.formatted(.list(type: .and))
            HintText("Next: \(list)")
        }
    }

    @ViewBuilder
    private var policies: some View {
        if form.repeats != .manual {
            field(Text("If the previous run is still going")) {
                Picker("If the previous run is still going", selection: $form.concurrency) {
                    Text("Skip").tag(TaskConcurrency.forbid)
                    Text("Queue").tag(TaskConcurrency.queue)
                    Text("Allow overlap").tag(TaskConcurrency.allow)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            field(Text("If the Mac was asleep at the time")) {
                Picker("If the Mac was asleep at the time", selection: $form.missed) {
                    Text("Skip").tag(TaskMissedPolicy.skip)
                    Text("Run once on wake").tag(TaskMissedPolicy.runOnce)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var isolation: some View {
        field(Text("Isolation")) {
            Picker("Isolation", selection: $form.mode) {
                Text("VM").tag(TaskRunMode.virtualMachine)
                Text("Docker").tag(TaskRunMode.dockerContainer)
                Text("Sandboxed").tag(TaskRunMode.sandboxed)
                Text("None").tag(TaskRunMode.unisolated)
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
        if form.mode == .unisolated {
            Banner(
                "None runs as your user with full access. Choose VM or Sandboxed unless this task needs your own Keychain or files.",
                kind: .warn)
            Toggle("I understand this task is not isolated", isOn: $form.consent)
                .accessibilityIdentifier("task-form-consent")
        } else if form.mode == .virtualMachine {
            HStack(alignment: .top, spacing: Spacing.md) {
                field(Text("Runtime")) {
                    Picker("Runtime", selection: $form.runtime) {
                        Text("Tart VM").tag(TaskRuntimeKind.tart)
                        Text("Container").tag(TaskRuntimeKind.container)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .accessibilityIdentifier("task-form-runtime")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                imageField.frame(maxWidth: .infinity, alignment: .leading)
            }
            HintText(
                "A fresh Tart VM or Apple container per run, deleted afterwards. The image must be one `kinhin image prepare` built, and it must already have the tools the check lists."
            )
        } else if form.mode == .dockerContainer {
            imageField
            HintText(
                "A fresh, locked-down Docker container per run, deleted afterwards. It is weaker than a VM: it shares one Linux kernel with your other containers. Docker must be running, and the image needs bash and the tools the check lists. Leave the image empty to use the one your Docker runners use."
            )
        } else {
            HStack(alignment: .top, spacing: Spacing.md) {
                field(Text("Profile")) {
                    Picker("Profile", selection: $form.profile) {
                        Text("Generic").tag(SandboxProfile.generic)
                        Text("Node").tag(SandboxProfile.node)
                        Text("Xcode").tag(SandboxProfile.xcode)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                field(Text("Network hosts (optional)")) {
                    TextField("Network hosts", text: $form.network).accessibilityIdentifier("task-form-network")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle("Inspect HTTPS", isOn: $form.inspectTLS)
                .toggleStyle(.checkbox)
                .disabled(!form.canInspectTLS)
                .accessibilityIdentifier("task-form-inspect-tls")
            if form.canInspectTLS {
                HintText(
                    "The sandbox decrypts HTTPS to these hosts and refuses a request meant for another site. Programs that pin certificates stop working."
                )
            } else {
                HintText("Inspect HTTPS needs a network host.")
            }
            sandbox
        }
    }

    private var imageField: some View {
        field(Text("Image (optional)")) {
            TextField("Image", text: $form.image).accessibilityIdentifier("task-form-image")
        }
    }

    /// "Sandboxed" from this sheet leaves `isolation:` strict, so it runs as a sandbox user and is refused without one.
    private var sandbox: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HintText(
                "Runs as a separate sandbox user, not as you, so it can't read your processes. No iOS Simulator or login-Keychain signing, and no network unless config.yaml lists hosts. To run it as you instead, set `isolation: shared` in config.yaml."
            )
            if let readiness = form.sandboxUser {
                if readiness.state == .ready {
                    StatusText(text: "The sandbox users are installed.", style: .ok)
                } else {
                    SandboxUserNotice(readiness: readiness)
                }
            } else {
                StatusText(text: "Checking the sandbox users…")
            }
        }
        .task { await form.checkSandboxUser() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await form.checkSandboxUser() }
        }
    }

    // MARK: - Check

    /// The check runs the task once on its runner. It proves the tools exist; it does not add the task. The button
    /// sits at the bottom of the form, under the secret rows.
    private var checkCard: some View {
        Card(
            title: "Check", subtitle: "Runs the task once on its runner, with a probe for each tool it needs.",
            layout: .fill,
            content: {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if form.isChecking {
                        HStack(spacing: Spacing.sm) {
                            ProgressView().controlSize(.small)
                            StatusText(text: "Checking on the runner…")
                        }
                    } else if let error = form.checkError {
                        StatusText(verbatim: error, style: .error).textSelection(.enabled)
                    } else if let report = form.checkReport {
                        CheckReportCard(report: report, note: TaskText.status(report.runStatus))
                    } else {
                        HintText("Not checked yet. A check is a real run, so it can have side effects.")
                    }
                    HStack {
                        Spacer(minLength: 0)
                        Button("Check", action: check)
                            .disabled(!canCheck)
                            .accessibilityIdentifier("task-form-check")
                    }
                }
            })
    }

    private var canCheck: Bool {
        form.canAdd && !form.isChecking && !form.isAnalyzing
    }
}
