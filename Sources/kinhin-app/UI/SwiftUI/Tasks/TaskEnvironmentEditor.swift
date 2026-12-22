import SwiftUI

/// The Environment card of the New Task sheet: one Name and masked Value field per variable.
struct TaskEnvironmentEditor: View {
    @Bindable var form: NewTaskForm

    var body: some View {
        Card(
            title: "Environment",
            subtitle: "Plain variables. Values are stored as text in config.yaml.",
            layout: .fill
        ) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if !form.envRows.isEmpty {
                    HStack(spacing: Spacing.sm) {
                        Text("Name")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(width: 170, alignment: .leading)
                        Text("Value")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(width: 28, height: 1)
                    }
                    ForEach($form.envRows) { $row in
                        HStack(spacing: Spacing.sm) {
                            TextField("Name", text: $row.name)
                                .labelsHidden()
                                .frame(width: 170)
                            RevealableSecureField(placeholder: "Value", text: $row.value)
                            Button {
                                form.removeEnvRow(row.id)
                            } label: {
                                Image(systemName: "minus")
                                    .frame(width: 16, height: 16)
                            }
                            .buttonStyle(.borderless)
                            .frame(width: 28)
                            .help("Remove variable")
                            .accessibilityLabel(Text("Remove variable"))
                        }
                    }
                }
                Button {
                    form.addEnvRow()
                } label: {
                    Label("Add variable", systemImage: "plus")
                }
                .controlSize(.small)
            }
            .accessibilityIdentifier("task-form-env")
        }
    }
}
