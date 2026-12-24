import KinhinKit
import SwiftUI

/// The sandbox users of `kinhin sandbox install`: whether they are there, and which one a run holds.
struct SandboxUsersCard: View {
    let model: IsolationModel

    var body: some View {
        Card(title: "Sandbox users", layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HintText(
                    "Tasks with `isolation: strict` and `runtime: sandboxed` run as one of these macOS users, not as you, so they can't read your processes."
                )
                if let readiness = model.sandboxUser {
                    status(readiness)
                } else {
                    StatusText(text: "Checking the sandbox users…")
                }
            }
        }
    }

    @ViewBuilder
    private func status(_ readiness: SandboxUserReadiness) -> some View {
        InsetRow(
            content: { Text("Status").typeStyle(.body).fontWeight(.medium) },
            trailing: { chip(readiness.state) })
        if readiness.state == .ready {
            ForEach(readiness.status.users, id: \.name) { user in
                InsetRow(
                    content: { RowLabel(verbatim: user.name, detail: "uid \(user.uid)") },
                    trailing: { user.busy ? Chip("Busy", tone: .accent) : Chip("Idle") })
            }
            perTaskStatus
            HintText("The app does not install them. Settings → Sandbox can remove them.")
        } else {
            SandboxUserNotice(readiness: readiness)
            if readiness.status.fix != nil || !readiness.toolProblems.isEmpty {
                HintText("The app does not install them. Run these commands yourself.")
            }
        }
    }

    /// Read-only: whether doctor says this Mac can make a fresh macOS user for each task. Until doctor has reported
    /// it, the row is a placeholder and says so, rather than claiming either answer.
    @ViewBuilder
    private var perTaskStatus: some View {
        if let available = model.ephemeralUsersAvailable {
            InsetRow(
                content: {
                    RowLabel(
                        "Ephemeral per-task users",
                        detail: available
                            ? "Doctor: each task gets a fresh macOS user, deleted when it finishes."
                            : "Doctor: this Mac can’t create per-task users.")
                },
                trailing: { available ? Chip("Available", tone: .ok) : Chip("Not available") })
        } else {
            InsetRow(
                content: {
                    RowLabel(
                        "Ephemeral per-task users",
                        detail: "Doctor has not checked this yet. Run kinhin doctor to see it.")
                },
                trailing: { Chip("Not checked") })
        }
    }

    private func chip(_ state: SandboxUserReadiness.State) -> Chip {
        switch state {
        case .ready: return Chip("Installed", tone: .ok)
        case .notInstalled: return Chip("Not installed")
        case .needsAttention: return Chip("Needs attention", tone: .warn)
        }
    }
}
