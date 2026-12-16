import KinhinKit
import SwiftUI

/// Settings → Sandbox: whether the kinhin sandbox users are installed, and
/// a button to remove them. State lives in `AppSectionModel`.
struct SandboxCard: View {
    let model: AppSectionModel

    var body: some View {
        Card(title: "Sandbox", layout: .fill) {
            VStack(spacing: Spacing.sm) {
                InsetRow(
                    content: { Text("Sandbox users").typeStyle(.body).fontWeight(.medium) },
                    trailing: {
                        Text("Installed")
                            .typeStyle(.body)
                            .foregroundStyle(StatusStyle.ok.color)
                    })
                HintText(
                    "Removes the kinhin sandbox users (kinhin-sandbox-*) and their home directories. Requires sudo.")
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Button("Uninstall sandbox") { model.uninstallSandbox() }
                    .accessibilityIdentifier("app-sandbox-uninstall")
                Spacer(minLength: 0)
            }
        }
    }
}
