import AppKit
import KinhinKit
import SwiftUI

/// Settings → Sandbox: whether the kinhin sandbox users are installed, and a button to remove them. State lives in
/// `AppSectionModel.sandboxCard`.
struct SandboxCard: View {
    let model: AppSectionModel

    private var state: SandboxCardModel { model.sandboxCard }

    var body: some View {
        Card(title: "Sandbox", layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                InsetRow(
                    content: { Text("Sandbox users").typeStyle(.body).fontWeight(.medium) },
                    trailing: {
                        if let readiness = state.readiness {
                            status(readiness.state)
                        } else {
                            ProgressView().controlSize(.small).accessibilityLabel("Working")
                        }
                    })
                if let readiness = state.readiness {
                    if readiness.state == .ready {
                        removalHint
                    } else {
                        SandboxUserNotice(readiness: readiness)
                        if readiness.status.installed { removalHint }
                    }
                    if readiness.status.installed {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                            if state.busy {
                                ProgressView().controlSize(.small).accessibilityLabel("Working")
                            }
                            Button("Uninstall sandbox") { state.uninstall() }
                                .disabled(state.busy)
                                .accessibilityIdentifier("app-sandbox-uninstall")
                            Spacer(minLength: 0)
                        }
                    }
                }
                if !state.line.text.isEmpty {
                    StatusText(verbatim: state.line.text, style: state.line.style)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("app-sandbox-status")
                }
            }
        }
        .task { await state.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await state.refresh() }
        }
    }

    private var removalHint: some View {
        HintText(
            "Removes the kinhin sandbox users (_kinhinsb*) and their home directories. Asks for your administrator password."
        )
    }

    @ViewBuilder
    private func status(_ state: SandboxUserReadiness.State) -> some View {
        switch state {
        case .ready:
            Text("Installed").typeStyle(.body).foregroundStyle(StatusStyle.ok.color)
        case .notInstalled:
            Text("Not installed").typeStyle(.body).foregroundStyle(StatusStyle.secondary.color)
        case .needsAttention:
            Text("Needs attention").typeStyle(.body).foregroundStyle(StatusStyle.warn.color)
        }
    }
}
