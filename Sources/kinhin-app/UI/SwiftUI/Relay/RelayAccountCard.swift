import KinhinKit
import SwiftUI

/// The Kinhin Relay card (design: Accounts · relay signed in / signed out / revoked / loading / save error, and the
/// wizard's Setup · step 1 (relay)). Signed out it offers the two sign-ins; signed in it shows the connection, the
/// trial when the relay reports one, the workspaces this Mac takes jobs from and who may send it jobs.
struct RelayAccountCard: View {
    @Bindable var model: RelayAccountModel
    var layout: CardLayout = .fill

    var body: some View {
        Group {
            if model.isSignedIn {
                signedIn
            } else {
                signedOut
            }
        }
        .relaySignInSheets(model)
        .accessibilityIdentifier("relay-account-card")
    }

    private var signedOut: some View {
        Card(
            title: "Kinhin Relay", subtitle: "Take jobs from a relay as well as from your forges.", layout: layout
        ) {
            HintText(
                "Sign in once and this Mac takes jobs from the relay's workspaces. No forge token is needed for them.")
            HStack(spacing: Spacing.md) {
                Button("Use the hosted service") { model.signInHosted() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isSigningIn)
                Button("Use my own relay…") { model.startSelfHost() }
                    .disabled(model.isSigningIn)
                Text("7-day free trial")
                    .typeStyle(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.greenText)
                if model.signIn == .checking { ProgressView().controlSize(.small) }
            }
        }
    }

    private var signedIn: some View {
        Card(title: Text("Kinhin Relay"), subtitle: Text(verbatim: model.subtitle), layout: layout) {
            Button("Remove") { model.remove() }
                .controlSize(.small)
                .accessibilityLabel("Remove the Kinhin Relay account")
        } content: {
            switch model.load {
            case .idle, .loading:
                StatusText(text: "Loading workspaces and sharing…")
            case .failed(let why):
                StatusText(verbatim: why, style: .error)
                Button("Sign in again") { model.retrySignIn() }
                    .buttonStyle(.borderedProminent)
            case .loaded:
                loaded
            }
        }
    }

    @ViewBuilder private var loaded: some View {
        if let error = model.saveError {
            StatusText(verbatim: error, style: .error)
        } else {
            StatusText(
                verbatim: String(
                    localized: "Connected. This Mac takes jobs from \(model.memberCount) workspaces.", bundle: .l10n,
                    comment: "Relay account card status; plural by the number of workspaces"),
                style: .ok)
        }
        if let days = model.trialDaysLeft {
            StatusText(
                verbatim: String(
                    localized: "\(days) days left in your free trial.", bundle: .l10n,
                    comment: "Relay account card; plural by the days left in the hosted trial"),
                style: .warn
            )
            .accessibilityIdentifier("relay-trial")
        }
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Workspaces").typeStyle(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
            HintText("This Mac takes jobs from the workspaces you tick.")
            if model.allWorkspaces.isEmpty {
                HintText("Your relay account has no workspaces yet. Create one on the relay's dashboard.")
            }
            ForEach(model.allWorkspaces, id: \.id) { workspace in
                Toggle(
                    isOn: Binding(
                        get: { model.isMember(workspace) }, set: { model.setMember(workspace, $0) })
                ) { Text(verbatim: workspace.name) }
                .toggleStyle(.checkbox)
                .disabled(model.saving)
            }
        }
        if let sharing = model.settings?.sharing {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Sharing").typeStyle(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                Picker(
                    "Sharing", selection: Binding(get: { sharing }, set: { model.setSharing($0) })
                ) {
                    Text("Only me").tag(RelaySharing.onlyMe)
                    Text("Anyone in these workspaces").tag(RelaySharing.anyone)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .disabled(model.saving)
                HintText(
                    sharing == .onlyMe
                        ? "Only me keeps your jobs on your own machines."
                        : "Anyone in these workspaces may send this Mac jobs.")
            }
        }
    }
}

extension View {
    /// The self-host address sheet and the device-code sheet, wherever a sign-in can start.
    func relaySignInSheets(_ model: RelayAccountModel) -> some View {
        modifier(RelaySignInSheets(model: model))
    }
}

private struct RelaySignInSheets: ViewModifier {
    @Bindable var model: RelayAccountModel

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $model.showsSelfHostSheet) { RelaySelfHostSheet(model: model) }
            .sheet(
                isPresented: Binding(
                    get: { model.showsSignInSheet }, set: { if !$0 { model.cancelSignIn() } })
            ) { RelayCodeSheet(model: model) }
    }
}
