import KinhinKit
import SwiftUI

/// The New Task sheet (`design/exports/sheets.png`).
struct NewTaskSheet: View {
    @Bindable var form: NewTaskForm
    let add: () -> Void
    let cancel: () -> Void

    var body: some View {
        SheetScaffold(title: "New task") {
            VStack(alignment: .leading, spacing: Spacing.md) {
                field(Text("Name")) {
                    TextField("Name", text: $form.name).accessibilityIdentifier("task-form-name")
                }
                field(Text("Command or script")) {
                    TextField("Command or script", text: $form.command)
                        .accessibilityIdentifier("task-form-command")
                }
                schedule
                policies
                isolation
                HStack(alignment: .top, spacing: Spacing.xl) {
                    StepperRow("Timeout (min)", value: $form.timeoutMinutes, in: 1...10_080)
                    StepperRow("Retries", value: $form.retries, in: 0...TaskDefinition.maxRetries)
                }
                if let error = form.saveError ?? form.problem { StatusText(verbatim: error, style: .error) }
            }
        } footer: {
            SheetConfirmFooter("Add Task", canConfirm: form.canAdd, confirm: add, cancel: cancel)
        }
        .onChange(of: form.draft()) { form.saveError = nil }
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
                field(Text("Time zone")) {
                    Picker("Time zone", selection: $form.timeZone) {
                        ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text(verbatim: $0).tag($0) }
                        if !TimeZone.knownTimeZoneIdentifiers.contains(form.timeZone) {
                            Text(verbatim: form.timeZone).tag(form.timeZone)
                        }
                    }
                }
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
        } else if form.mode == .virtualMachine {
            HintText(
                "A fresh Tart VM per run, deleted afterwards. It needs a prepared image and Softnet, and can’t limit the network to listed hosts."
            )
        } else {
            HintText("No iOS Simulator or login-Keychain signing, and no network unless config.yaml lists hosts.")
        }
    }
}
