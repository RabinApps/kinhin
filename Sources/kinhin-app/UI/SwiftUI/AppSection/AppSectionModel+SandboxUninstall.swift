import KinhinKit
import SwiftUI

extension AppSectionModel {
    /// Uninstalls the kinhin sandbox users (macOS only).
    func uninstallSandbox() {
        // Best-effort: run `kinhin sandbox uninstall` via the shell.
        Task {
            do {
                let shell = Shell()
                let result = try await shell.run(["/usr/bin/sudo", "kinhin", "sandbox", "uninstall"])
                if result.succeeded {
                    resetLine = StatusLine(
                        text: String(
                            localized: "Sandbox users removed", bundle: .l10n, comment: "Sandbox uninstall status"))
                } else {
                    resetLine = StatusLine(
                        text: String(
                            localized: "Sandbox uninstall failed: \(result.stderr)", bundle: .l10n,
                            comment: "Sandbox uninstall status"))
                }
            } catch {
                resetLine = StatusLine(
                    text: String(
                        localized: "Sandbox uninstall failed: \(error.localizedDescription)", bundle: .l10n,
                        comment: "Sandbox uninstall status"))
            }
        }
    }
}
