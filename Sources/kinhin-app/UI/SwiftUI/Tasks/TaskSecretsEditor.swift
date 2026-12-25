import SwiftUI

/// The Secrets card of the New Task sheet: name, Keychain item, masked value and an Env toggle per secret. The typed
/// value goes to the Keychain when the task is checked or added; saved tasks show only whether the item is stored.
/// With Env on, the run also gets the value as `$NAME` in its environment (`env: true`), beside the file.
struct TaskSecretsEditor: View {
    @Bindable var form: NewTaskForm

    var body: some View {
        Card(
            title: "Secrets",
            subtitle:
                "Values go to the Keychain. Tick Env to also export the value as $NAME for programs that read the environment.",
            layout: .fill
        ) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if !form.allowsEnvSecrets {
                    HintText(verbatim: envHelp)
                }
                if !form.secretRows.isEmpty {
                    HStack(spacing: Spacing.sm) {
                        Text("Name")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(width: 120, alignment: .leading)
                        Text("Keychain item")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(width: 124, alignment: .leading)
                        Text("Value")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Env")
                            .typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                            .frame(width: 30, alignment: .leading)
                        Color.clear.frame(width: 64, height: 1)
                        Color.clear.frame(width: 28, height: 1)
                    }
                    ForEach($form.secretRows) { $row in
                        let item = row.item.trimmingCharacters(in: .whitespaces)
                        let showStatus = !item.isEmpty && row.value.isEmpty
                        HStack(spacing: Spacing.sm) {
                            TextField("Name", text: $row.name)
                                .labelsHidden()
                                .frame(width: 120)
                            TextField("Keychain item", text: $row.item)
                                .labelsHidden()
                                .frame(width: 124)
                            RevealableSecureField(placeholder: "Value", text: $row.value)
                            Toggle(isOn: $row.env) {
                                Text("Env")
                            }
                            .labelsHidden()
                            .toggleStyle(.checkbox)
                            .frame(width: 30, alignment: .leading)
                            .disabled(!form.allowsEnvSecrets)
                            .help(envHelp)
                            .accessibilityLabel(Text("Also set as an environment variable"))
                            Group {
                                if showStatus {
                                    SecretStoredStatus(item: item, refreshToken: form.secretRevision)
                                } else {
                                    Color.clear.frame(width: 1, height: 1)
                                }
                            }
                            .frame(width: 64, alignment: .leading)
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

    /// What the Env toggle does, or why the chosen isolation disables it. The same sentence is the hint above the rows.
    private var envHelp: String {
        if form.mode == .dockerContainer {
            return String(
                localized: "A Docker task gets its secrets as files only. For Env, choose VM or Sandboxed.",
                bundle: .l10n, comment: "Secrets card hint and Env tooltip when isolation is Docker")
        }
        if !form.allowsEnvSecrets {
            return String(
                localized:
                    "Env needs Isolation VM or Sandboxed (isolation strict). Under None, another job of your user can read the environment.",
                bundle: .l10n,
                comment: "Secrets card hint and Env tooltip when isolation is none")
        }
        return String(
            localized: "Also set as an environment variable", bundle: .l10n, comment: ".help in TaskSecretsEditor")
    }
}
