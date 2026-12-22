import KinhinKit
import SwiftUI

/// The switch for tasks sandboxed as the user's own account (`isolation: shared` with `runtime: sandboxed`). It is
/// off until an administrator turns it on: the answer lives in a file only root can write (`OwnUserSandboxPolicy`),
/// so flipping the switch makes macOS ask for an administrator.
struct SandboxOwnUserCard: View {
    let model: IsolationModel

    var body: some View {
        Card(title: "Sandbox as your own user", layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                InsetRow(
                    content: {
                        RowLabel(
                            "Allow tasks sandboxed as you", detail: "`isolation: shared` with `runtime: sandboxed`")
                    },
                    trailing: {
                        Toggle(
                            "Allow tasks sandboxed as you",
                            isOn: Binding(
                                get: { model.ownUserAllowed },
                                set: { allowed in Task { await model.setOwnUser(allowed: allowed) } })
                        )
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .disabled(model.changingOwnUser)
                        .accessibilityIdentifier("isolation-own-user-sandbox")
                    })
                HintText(
                    "Off until an administrator turns it on, because such a task can read the variables of your other programs. Changing it asks for an administrator’s name and password. While it is off these tasks are refused, and `isolation: strict` runs them as a sandbox user."
                )
                if let status = model.ownUserStatus {
                    StatusText(verbatim: status.text, style: status.style)
                }
            }
        }
    }
}
