import SwiftUI

/// The first screen of setup (design: Setup · choose, and Setup · choose (dark)): a welcome, then two equal cards.
/// Each card says what the choice means in four icon rows (the comparison lives in the cards), with its actions at the
/// bottom. Single host runs the existing wizard unchanged; Multi-host signs this Mac in to a relay: hosted,
/// self-hosted with alchemy.new, or one already running at an address.
struct RelayChoiceView: View {
    let wizard: WizardModel

    var body: some View {
        VStack(spacing: Spacing.xl) {
            welcome
            HStack(alignment: .top, spacing: Spacing.lg) {
                singleHost
                multiHost
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, Spacing.xxl)
        .padding(.vertical, Spacing.xxl)
        .background(Palette.grouped)
        .relaySignInSheets(wizard.relay)
    }

    private var welcome: some View {
        VStack(spacing: Spacing.sm + 2) {
            AppMark()
            Text("Welcome to kinhin")
                .typeStyle(.display)
                .accessibilityAddTraits(.isHeader)
            HintText("Choose how this Mac picks up CI jobs. You can change it later in Accounts.")
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var singleHost: some View {
        ChoiceCard(
            symbol: "desktopcomputer", tint: Palette.secondaryText, title: Text("Single host"),
            summary: Text("Run jobs on this Mac with your own forge tokens."), highlighted: false,
            facts: [
                ChoiceFact(symbol: "pin", text: Text("Jobs run on this Mac only")),
                ChoiceFact(symbol: "moon.zzz", text: Text("Jobs wait while this Mac is off")),
                ChoiceFact(symbol: "key", text: Text("Each forge needs an access token on this Mac")),
                ChoiceFact(symbol: "tag", text: Text("Free")),
            ], factTint: Palette.secondaryText
        ) {
            VStack(spacing: Spacing.xs + 2) {
                Button {
                    wizard.chooseSingleHost()
                } label: {
                    Text("Set up this Mac").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .accessibilityIdentifier("setup-single-host")
                HintText("Three steps: connect your code, get this Mac ready, then review and start.")
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var multiHost: some View {
        ChoiceCard(
            symbol: "point.3.connected.trianglepath.dotted", tint: Palette.accent, title: Text("Multi-host"),
            summary: Text("Share jobs across Macs and providers through a relay."), highlighted: true,
            facts: [
                ChoiceFact(symbol: "square.stack.3d.up", text: Text("Several Macs share jobs through one relay")),
                ChoiceFact(
                    symbol: "arrow.triangle.branch",
                    text: Text("Jobs move to another Mac or a provider such as Blacksmith when this one is off")),
                ChoiceFact(
                    symbol: "checkmark.shield",
                    text: Text("The relay holds the forge connection, so this Mac needs no token")),
                ChoiceFact(
                    symbol: "gift", text: Text("Free to self-host, or try Kinhin Relay free for 7 days.")),
            ], factTint: Palette.green
        ) {
            VStack(spacing: Spacing.md) {
                Button {
                    wizard.chooseHostedRelay()
                } label: {
                    Text("Try Kinhin Relay free for 7 days").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("setup-hosted")
                VStack(spacing: Spacing.xs + 2) {
                    Button {
                        wizard.chooseSelfHostedRelay()
                    } label: {
                        Text("Self-host with one-click deploy").frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .accessibilityIdentifier("setup-self-host")
                    HintText("Deploys your own relay with alchemy.new, then signs this Mac in to it.")
                        .multilineTextAlignment(.center)
                }
                existingRelay
            }
            .disabled(wizard.relay.isSigningIn)
        }
    }

    /// A relay that is already running (a deployment, or `http://localhost:3000` on this Mac): its address, then
    /// the same code-match sign-in as the hosted service.
    private var existingRelay: some View {
        let relay = wizard.relay
        return VStack(alignment: .leading, spacing: Spacing.xs + 2) {
            Text("Already run a relay?")
                .typeStyle(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            HStack(spacing: Spacing.sm) {
                TextField(
                    "Relay address", text: Bindable(relay).selfHostAddress,
                    prompt: Text(verbatim: "https://relay.example.com")
                )
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .accessibilityIdentifier("setup-relay-address")
                .onSubmit { wizard.signInToExistingRelay() }
                Button("Sign in") { wizard.signInToExistingRelay() }
                    .controlSize(.large)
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
}

/// kinhin's icon, drawn: the ring on a white rounded square (assets/brand/icon.svg). White in Dark Mode too, as the
/// Dock shows it.
private struct AppMark: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Palette.separator))
            .overlay(Circle().strokeBorder(Color.black, lineWidth: 3).frame(width: 30, height: 30))
            .frame(width: 56, height: 56)
            .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
            .accessibilityHidden(true)
    }
}

/// One row of a choice card: a symbol and a sentence.
private struct ChoiceFact: Identifiable {
    let symbol: String
    let text: Text
    var id: String { symbol }
}

/// A choice: a tinted badge, title and one line; four facts; then its actions pinned to the bottom.
private struct ChoiceCard<Actions: View>: View {
    let symbol: String
    let tint: Color
    let title: Text
    let summary: Text
    let highlighted: Bool
    let facts: [ChoiceFact]
    let factTint: Color
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack(alignment: .center, spacing: Spacing.md) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    title.typeStyle(.title).accessibilityAddTraits(.isHeader)
                    summary.typeStyle(.body).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: Spacing.sm + 2) {
                ForEach(facts) { fact in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm + 2) {
                        Image(systemName: fact.symbol)
                            .foregroundStyle(factTint)
                            .frame(width: 16)
                            .accessibilityHidden(true)
                        fact.text.typeStyle(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Spacing.sm)
            actions
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.xl))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.xl)
                .strokeBorder(highlighted ? Palette.accent : Palette.separator, lineWidth: 1))
    }
}
