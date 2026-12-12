import KinhinKit
import SwiftUI

/// What a sandboxed task may do under each profile, listed from the policy that is built for a run.
struct SandboxProfileCard: View {
    @Bindable var model: IsolationModel

    var body: some View {
        let policy = model.sandboxPolicy
        Card(
            title: "Sandbox profile",
            subtitle: "A task picks one with `profile:`, and adds hosts with `network:` and paths with `allow_read:`.",
            layout: .fill
        ) {
            Picker("Sandbox profile", selection: $model.profile) {
                ForEach(SandboxProfile.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            HStack(alignment: .top, spacing: Spacing.lg) {
                paths(Text("Can write"), policy.writable.map(display))
                paths(Text("Cannot read"), unreadable(policy) + [otherRuns])
            }
            HintText("The run’s own folder, its tools and what `allow_read:` names can still be read.")
            if model.profile == .xcode {
                HintText("This profile opens the temporary folder your apps share: use it for code you trust.")
            }
            SectionHeader("Network allow-list")
            if policy.allowedDomains.isEmpty {
                StatusText(text: "No network.")
            } else {
                ForEach(policy.allowedDomains, id: \.self) { domain in
                    InsetRow(content: { RowLabel(verbatim: domain) })
                }
            }
            StatusText(
                text: "The iOS Simulator and code signing with the login Keychain are not available.", style: .warn)
        }
    }

    /// Only the outermost folders, as designed, and not the marker `SandboxReaper` tells a run's processes by.
    private func unreadable(_ policy: SandboxPolicy) -> [String] {
        policy.unreadable.filter { path in
            !path.hasSuffix("/.outside-marker")
                && !policy.unreadable.contains { path.hasPrefix($0 + "/") || "/private\(path)".hasPrefix($0 + "/") }
        }.map(display)
    }

    private var otherRuns: String {
        String(localized: "Other tasks' folders", bundle: .l10n, comment: "Sandbox profile: something unreadable")
    }

    private func display(_ path: String) -> String {
        let home = NSHomeDirectory()
        let short = path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path[...].description
        return short.hasPrefix("/<run>") ? "<run>" + short.dropFirst("/<run>".count) : short
    }

    private func paths(_ title: Text, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            title.typeStyle(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
            ForEach(items, id: \.self) { item in
                Text(verbatim: item)
                    .typeStyle(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
