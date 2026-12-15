import AppKit
import KinhinKit
import SwiftUI

/// Why a strict sandboxed task would be refused, and the commands to type in Terminal, shown on the Isolation page
/// and in the New Task sheet. Draws nothing once the sandbox users are ready.
struct SandboxUserNotice: View {
    let readiness: SandboxUserReadiness

    var body: some View {
        if readiness.state != .ready {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                banner
                ForEach(readiness.problems, id: \.self) { StatusText(verbatim: $0, style: .error) }
                if !readiness.toolProblems.isEmpty { tools }
                if let install = readiness.status.fix { self.install(install) }
            }
        }
    }

    private var banner: Banner {
        readiness.state == .notInstalled
            ? Banner(
                "The sandbox users aren't installed. Strict sandboxed tasks are refused until they are.", kind: .warn)
            : Banner("The sandbox users aren't ready. Strict sandboxed tasks may be refused.", kind: .warn)
    }

    private var tools: some View {
        command(
            readiness.state == .notInstalled
                ? Text(
                    "First, install the tools where the sandbox users can reach them (needs Homebrew in /opt/homebrew):"
                )
                : Text("Install the tools where the sandbox users can reach them (needs Homebrew in /opt/homebrew):"),
            SandboxUserStatus.toolsInstallCommand, identifier: "sandbox-user-copy-tools")
    }

    private func install(_ install: String) -> some View {
        command(
            readiness.state == .notInstalled
                ? Text("Install the sandbox users in Terminal:") : Text("Repair them in Terminal:"),
            install, identifier: "sandbox-user-copy-install")
    }

    private func command(_ caption: Text, _ command: String, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                HintText(caption)
                Spacer(minLength: Spacing.sm)
                Button("Copy command") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command, forType: .string)
                }
                .controlSize(.small)
                .accessibilityIdentifier(identifier)
            }
            Text(verbatim: command)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.sm)
                .formSurface(cornerRadius: Radius.md)
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}
