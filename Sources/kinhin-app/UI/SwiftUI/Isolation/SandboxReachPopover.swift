import SwiftUI

/// What a sandboxed task can still reach, opened from the Isolation page's banner. Every line is something the
/// hostile-job tests saw hold; `docs/security.md` "Known limits" is the long form.
struct SandboxReachPopover: View {
    static let guideURL = URL(string: "https://github.com/RabinApps/kinhin/blob/main/docs/isolation.md")

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("What a sandboxed task can still reach")
                .font(.system(size: 13, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            section(
                Text("As your own user (`isolation: shared`)"),
                Text(
                    "The variables and arguments of your other programs, and files outside your home folder such as /Applications, /opt and /usr/local."
                ))
            section(
                Text("With the xcode profile, as your own user"),
                Text(
                    "Also your temp folder and launchd: it can read the variables set in launchd and start, disable or remove loaded jobs. kinhin puts back what it can."
                ))
            section(
                Text("As a sandbox user (`isolation: strict`)"),
                Text("Only what every user of this Mac can read. The hostile tests found nothing more."))
            section(
                Text("Network"),
                Text(
                    "Only the hosts in `network:`. An allowed host can be asked for other sites it serves, unless the task sets `inspect_tls: true`."
                ))
            section(
                Text("Closed"),
                Text("Shared memory is refused, and a git hook a task plants stays in its run."))
            if let url = Self.guideURL {
                Link("Read the Isolation guide", destination: url).font(.system(size: 12, weight: .medium))
            }
        }
        .padding(Spacing.lg)
        .frame(width: 360, alignment: .leading)
    }

    private func section(_ title: Text, _ detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title.font(.system(size: 12, weight: .semibold))
            detail.font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Sandbox reach") { SandboxReachPopover() }
