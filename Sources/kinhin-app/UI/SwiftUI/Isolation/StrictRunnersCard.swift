import KinhinKit
import SwiftUI

/// `strict_runners_per_vm` (`design/exports/isolation.png`, "Runners per strict VM"): how many runners share one
/// `strict` Tart VM. Off at 1; above 1 there is no VM boundary between those jobs.
struct StrictRunnersCard: View {
    @Environment(\.isCompactWindow) private var isCompact
    @Bindable var model: IsolationModel

    var body: some View {
        Card(
            title: "Runners per strict VM", subtitle: "`strict_runners_per_vm` in config.yaml. Off by default.",
            layout: .fill
        ) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if let status = model.strictRunnersStatus {
                    Banner(verbatim: status.text, kind: .error)
                }
                // Compact windows stack the chip under the stepper, as the design draws it.
                ViewThatFits(in: .horizontal) {
                    if !isCompact {
                        HStack(alignment: .top, spacing: Spacing.sm) {
                            stepper
                            Spacer(minLength: Spacing.sm)
                            chip
                        }
                    }
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        stepper
                        chip
                    }
                }
                HintText(
                    "Above 1, runners share one Tart VM as separate guest users. There is no VM boundary between those jobs, only a Unix user. Apple containers stay at 1."
                )
                if let held = heldText {
                    StatusText(verbatim: held, style: .warn)
                } else if model.strictRunnersInForce > 1 {
                    StatusText(
                        text:
                            "Runners share each strict Tart VM. Those jobs share the guest's network, disk, memory and kernel.",
                        style: .warn)
                }
            }
        }
    }

    private var stepper: some View {
        StepperRow(
            "Runners per strict VM",
            value: Binding(get: { model.strictRunners }, set: { model.setStrictRunners($0) }),
            in: IsolationModel.strictRunnersRange,
            hint: Text("1 to 8. At 1, every job has a VM to itself."), fieldID: "isolation-strict-runners")
    }

    @ViewBuilder
    private var chip: some View {
        if model.strictRunners > 1 && model.strictRunnersInForce == 1 {
            Chip("Held at 1", tone: .warn)
        } else if model.strictRunnersInForce > 1 {
            Chip("On", tone: .warn)
        } else {
            Chip("Off")
        }
    }

    /// Set above 1, but an account that can't share a VM holds every `strict` VM to one runner.
    private var heldText: String? {
        guard model.strictRunners > 1, model.strictRunnersInForce == 1 else { return nil }
        let names = model.strictRunnersHeldBy.formatted(.list(type: .and))
        return String(
            localized:
                "Held at 1: \(names) can't share a VM, and one such account holds every strict VM to one runner.",
            bundle: .l10n, comment: "Isolation page; %@ is a list of accounts, each as name (forge)")
    }
}
