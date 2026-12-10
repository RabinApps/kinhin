import SwiftUI

/// The first screen of setup (design: Setup · choose, and Setup · choose (compare open)). Single host runs the
/// existing wizard unchanged; Multi-host signs this Mac in to a relay, self-hosted or hosted. A collapsed Compare
/// disclosure opens a scrollable table of the differences.
struct RelayChoiceView: View {
    let wizard: WizardModel
    @State private var compareOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("How do you want to run jobs?")
                    .typeStyle(.display)
                    .accessibilityAddTraits(.isHeader)
                HintText("Pick one to start. Both run jobs on this Mac.")
            }
            .padding(.top, Spacing.xl)
            HStack(alignment: .top, spacing: Spacing.lg) {
                singleHost
                multiHost
            }
            .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup(isExpanded: $compareOpen) {
                ScrollView { RelayCompareTable().padding(.top, Spacing.sm) }
                    .frame(maxHeight: 260)
            } label: {
                Text("Compare").typeStyle(.emphasis)
            }
            .accessibilityIdentifier("setup-compare")
            Spacer(minLength: 0)
            HintText("You can change this later in Accounts, or from Setup… in the menu bar.")
                .padding(.bottom, Spacing.lg)
        }
        .padding(.horizontal, Spacing.xxl)
        .relaySignInSheets(wizard.relay)
    }

    private var singleHost: some View {
        column(highlighted: false) {
            Text("Single host").typeStyle(.title)
            HintText(
                "Jobs run on this Mac. You connect each forge with its own access token, the way kinhin has always worked."
            )
            Button("Set up this Mac") { wizard.chooseSingleHost() }
                .accessibilityIdentifier("setup-single-host")
        }
    }

    private var multiHost: some View {
        column(highlighted: true) {
            Text("Multi-host").typeStyle(.title)
            HintText("Jobs reach this Mac through a relay, so several Macs and other providers can share the work.")
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button("Self-host with one-click deploy") { wizard.chooseSelfHostedRelay() }
                    .accessibilityIdentifier("setup-self-host")
                HintText("Deploys your own relay with alchemy.new, then signs this Mac in to it.")
            }
            existingRelay
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button("Use the hosted service") { wizard.chooseHostedRelay() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("setup-hosted")
                Text("7-day free trial")
                    .typeStyle(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.greenText)
            }
        }
        .disabled(wizard.relay.isSigningIn)
    }

    /// A relay that is already running (a deployment, or `http://localhost:3000` on this Mac): its address, then
    /// the same code-match sign-in as the hosted service.
    private var existingRelay: some View {
        let relay = wizard.relay
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            HintText("If you already run a relay, enter its address to sign this Mac in to it.")
            HStack(spacing: Spacing.sm) {
                TextField(
                    "Relay address", text: Bindable(relay).selfHostAddress,
                    prompt: Text(verbatim: "https://relay.example.com")
                )
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("setup-relay-address")
                .onSubmit { wizard.signInToExistingRelay() }
                Button("Sign in") { wizard.signInToExistingRelay() }
                    .accessibilityIdentifier("setup-relay-sign-in")
                    .disabled(relay.selfHostAddress.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if relay.signIn == .checking {
                StatusText(text: "Checking the address…")
            } else if let error = relay.selfHostError, !relay.showsSelfHostSheet {
                StatusText(verbatim: error, style: .error)
                    .accessibilityIdentifier("setup-relay-error")
            }
        }
    }

    private func column(highlighted: Bool, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) { content() }
            .padding(Spacing.xl)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.xl))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.xl)
                    .strokeBorder(highlighted ? Palette.accent : Palette.separator, lineWidth: 1))
    }
}

/// The Compare table: one row per difference between a single host and a relay.
struct RelayCompareTable: View {
    struct Row: Identifiable {
        let topic: String
        let single: String
        let multi: String
        var id: String { topic }
    }

    static var rows: [Row] {
        [
            Row(
                topic: String(localized: "Machines", bundle: .l10n, comment: "Setup Compare table row heading"),
                single: String(
                    localized: "This Mac only", bundle: .l10n, comment: "Setup Compare table, Single host column"),
                multi: String(
                    localized: "Several Macs, all through one relay", bundle: .l10n,
                    comment: "Setup Compare table, Multi-host column")),
            Row(
                topic: String(
                    localized: "External providers such as Blacksmith", bundle: .l10n,
                    comment: "Setup Compare table row heading"),
                single: String(
                    localized: "Not available", bundle: .l10n, comment: "Setup Compare table, Single host column"),
                multi: String(
                    localized: "Jobs can go to them when you add one", bundle: .l10n,
                    comment: "Setup Compare table, Multi-host column")),
            Row(
                topic: String(
                    localized: "Failover when this Mac is off or offline", bundle: .l10n,
                    comment: "Setup Compare table row heading"),
                single: String(
                    localized: "Jobs wait until this Mac is back", bundle: .l10n,
                    comment: "Setup Compare table, Single host column"),
                multi: String(
                    localized: "Jobs move to another machine or provider", bundle: .l10n,
                    comment: "Setup Compare table, Multi-host column")),
            Row(
                topic: String(
                    localized: "Forge access token on this Mac", bundle: .l10n,
                    comment: "Setup Compare table row heading"),
                single: String(
                    localized: "Needed for every forge", bundle: .l10n,
                    comment: "Setup Compare table, Single host column"),
                multi: String(
                    localized: "Not needed: the relay holds the forge connection", bundle: .l10n,
                    comment: "Setup Compare table, Multi-host column")),
            Row(
                topic: String(localized: "Cost", bundle: .l10n, comment: "Setup Compare table row heading"),
                single: String(localized: "Free", bundle: .l10n, comment: "Setup Compare table, Single host column"),
                multi: String(
                    localized: "Free to self-host. The hosted service starts with a 7-day free trial.", bundle: .l10n,
                    comment: "Setup Compare table, Multi-host column")),
            Row(
                topic: String(localized: "Where it runs", bundle: .l10n, comment: "Setup Compare table row heading"),
                single: String(
                    localized: "On this Mac", bundle: .l10n, comment: "Setup Compare table, Single host column"),
                multi: String(
                    localized: "On this Mac, your other Macs and any provider you add", bundle: .l10n,
                    comment: "Setup Compare table, Multi-host column")),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs + 2) {
            line(Text(verbatim: ""), Text("Single host"), Text("Multi-host"), header: true)
            ForEach(Self.rows) { row in
                line(Text(verbatim: row.topic), Text(verbatim: row.single), Text(verbatim: row.multi), header: false)
                    .padding(.vertical, Spacing.sm)
                    .background(RoundedRectangle(cornerRadius: Radius.md).fill(Palette.grouped))
                    .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("setup-compare-table")
    }

    private func line(_ topic: Text, _ single: Text, _ multi: Text, header: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
            Group {
                topic.typeStyle(header ? .caption : .body).fontWeight(.medium)
                    .frame(width: 200, alignment: .leading)
                single.typeStyle(header ? .caption : .body).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                multi.typeStyle(header ? .caption : .body)
                    .foregroundStyle(header ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Spacing.md - 2)
    }
}
