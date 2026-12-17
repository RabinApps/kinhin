import SwiftUI

/// The info button on the Fleet tab's Queue ETA card: a popover that explains
/// how the queue, job and step estimates are built.
struct FleetETAHelp: View {
    @State private var internalShowing = false
    private let presented: Binding<Bool>?

    init() {
        presented = nil
    }

    /// Lets tests and screenshots open the popover without clicking.
    init(isPresented: Binding<Bool>) {
        presented = isPresented
    }

    private var showing: Binding<Bool> {
        presented ?? $internalShowing
    }

    var body: some View {
        Button {
            showing.wrappedValue.toggle()
        } label: {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("How Queue ETA works")
        .accessibilityLabel("How Queue ETA works")
        .accessibilityIdentifier("fleet-eta-info")
        .popover(isPresented: showing, arrowEdge: .bottom) {
            FleetETAHelpPopover()
        }
    }
}

/// The explanation shown in the Queue ETA info popover.
struct FleetETAHelpPopover: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("How Queue ETA works")
                .typeStyle(.emphasis)
            Text("Kinhin records how long finished jobs and their steps take.")
                .typeStyle(.caption)
                .foregroundStyle(.secondary)
            Text(
                "Queue ETA uses the mean of successful samples in the lookback window, grouped by runtime when enough samples exist, and subtracts time already spent by running jobs."
            )
            .typeStyle(.caption)
            .foregroundStyle(.secondary)
            Text(
                "Each queued job is placed in the next free job slot for its runtime. Each running job and step shows the time left from its typical duration."
            )
            .typeStyle(.caption)
            .foregroundStyle(.secondary)
            Text("Step estimates match finished steps by name, preferring the job's runtime.")
                .typeStyle(.caption)
                .foregroundStyle(.secondary)
            Text("Failed, cancelled, timed-out and skipped jobs do not count as samples.")
                .typeStyle(.caption)
                .foregroundStyle(.secondary)
            Text("Confidence reflects sample spread, recency and runtime coverage.")
                .typeStyle(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Spacing.md)
        .frame(width: 320, alignment: .leading)
        .accessibilityIdentifier("fleet-eta-help-popover")
    }
}
