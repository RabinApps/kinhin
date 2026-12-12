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
            HintText("The app never runs sudo. `kinhin sandbox status` also checks that sudo lets you run as them.")
        } else {
            SandboxUserNotice(readiness: readiness)
            if readiness.status.fix != nil || !readiness.toolProblems.isEmpty {
                HintText("The app never runs sudo. Run these commands yourself.")
            }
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
