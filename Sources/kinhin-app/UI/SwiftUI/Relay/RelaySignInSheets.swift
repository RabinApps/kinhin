import SwiftUI

/// "Connect to your own relay" (design: Setup · self-host idle / error): open the alchemy.new deploy, paste the
/// address it gives, then sign in. The address is checked before the sign-in starts.
struct RelaySelfHostSheet: View {
    @Bindable var model: RelayAccountModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetScaffold(title: "Connect to your own relay") {
            HintText("Deploy the relay with alchemy.new, then paste the address it gives you.")
            Button("Open alchemy.new") { model.openSelfHostDeploy() }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Relay address").typeStyle(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                TextField(
                    "Relay address", text: $model.selfHostAddress, prompt: Text(verbatim: "https://relay.example.com")
                )
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("relay-selfhost-address")
                .onSubmit { model.signInSelfHosted() }
            }
            if model.signIn == .checking {
                StatusText(text: "Checking the address…")
            } else if let error = model.selfHostError {
                StatusText(verbatim: error, style: .error)
                    .accessibilityIdentifier("relay-selfhost-error")
            }
        } footer: {
            HStack(spacing: Spacing.sm) {
                Spacer()
                Button("Cancel") {
                    model.cancelSignIn()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Sign in") { model.signInSelfHosted() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(
                        model.selfHostAddress.trimmingCharacters(in: .whitespaces).isEmpty
                            || model.signIn == .checking)
            }
        }
    }
}

/// "Sign in to your relay" (design: Setup · relay sign-in waiting / expired / update): the device code while the
/// person approves this Mac in the browser, or why the sign-in ended.
struct RelayCodeSheet: View {
    let model: RelayAccountModel

    var body: some View {
        SheetScaffold(title: "Sign in to your relay") {
            switch model.signIn {
            case .waiting(let code, _):
                HintText("Enter this code on the page that opened in your browser, then approve this Mac.")
                Text(verbatim: code)
                    .typeStyle(.display)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.md)
                    .background(Palette.grouped, in: RoundedRectangle(cornerRadius: Radius.lg))
                    .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.separator, lineWidth: 1))
                    .accessibilityIdentifier("relay-device-code")
                HStack(spacing: Spacing.sm) {
                    Button("Copy code") { model.copyCode() }
                    Button("Open the page again") { model.openCodePage() }
                }
                .controlSize(.small)
                StatusText(text: "Waiting for you to approve this Mac…")
            case .expired:
                StatusText(
                    text: "The code expired before it was approved. Start again to get a new one.", style: .error)
            case .updateRequired(let why), .failed(let why):
                StatusText(verbatim: why, style: .error)
            case .idle, .checking:
                EmptyView()
            }
        } footer: {
            HStack(spacing: Spacing.sm) {
                Spacer()
                switch model.signIn {
                case .waiting:
                    Button("Cancel") { model.cancelSignIn() }.keyboardShortcut(.cancelAction)
                case .updateRequired:
                    Button("Close") { model.cancelSignIn() }.keyboardShortcut(.cancelAction)
                    Button("Open Settings") {
                        model.cancelSignIn()
                        model.onOpenSettings?()
                    }
                    .keyboardShortcut(.defaultAction)
                default:
                    Button("Cancel") { model.cancelSignIn() }.keyboardShortcut(.cancelAction)
                    Button("Start again") { model.retrySignIn() }.keyboardShortcut(.defaultAction)
                }
            }
        }
    }
}
