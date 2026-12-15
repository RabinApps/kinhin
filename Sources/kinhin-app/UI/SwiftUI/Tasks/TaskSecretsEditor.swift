import SwiftUI

/// The Secrets card of the New Task sheet: name, Keychain item and masked value per secret. The typed value goes to
/// the Keychain when the task is checked or added; saved tasks show only whether the item is stored.
struct TaskSecretsEditor: View {
    @Bindable var form: NewTaskForm

    var body: some View {
        Card(
            title: "Secrets",
            subtitle: "Values go to the Keychain. Saved tasks show only whether each item is stored.",
            layout: .fill
        ) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if !form.secretRows.isEmpty {
                    HStack(spacing: Spacing.sm) {
                        Text("Name")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(width: 128, alignment: .leading)
                        Text("Keychain item")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(width: 132, alignment: .leading)
                        Text("Value")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(width: 72, height: 1)
                        Color.clear.frame(width: 28, height: 1)
                    }
                    ForEach($form.secretRows) { $row in
                        let item = row.item.trimmingCharacters(in: .whitespaces)
                        let showStatus = !item.isEmpty && row.value.isEmpty
                        HStack(spacing: Spacing.sm) {
                            TextField("Name", text: $row.name)
                                .labelsHidden()
                                .frame(width: 128)
                            TextField("Keychain item", text: $row.item)
                                .labelsHidden()
                                .frame(width: 132)
                            RevealableSecureField(placeholder: "Value", text: $row.value)
                            Group {
                                if showStatus {
                                    SecretStoredStatus(item: item, refreshToken: form.secretRevision)
                                } else {
                                    Color.clear.frame(width: 1, height: 1)
                                }
                            }
                            .frame(width: 72, alignment: .leading)
                            Button {
                                form.removeSecretRow(row.id)
                            } label: {
                                Image(systemName: "minus")
                                    .frame(width: 16, height: 16)
                            }
                            .buttonStyle(.borderless)
                            .frame(width: 28)
                            .help("Remove secret")
                            .accessibilityLabel(Text("Remove secret"))
                        }
                    }
                }
                Button {
                    form.addSecretRow()
                } label: {
                    Label("Add secret", systemImage: "plus")
                }
                .controlSize(.small)
            }
            .accessibilityIdentifier("task-form-secrets")
        }
    }
}
