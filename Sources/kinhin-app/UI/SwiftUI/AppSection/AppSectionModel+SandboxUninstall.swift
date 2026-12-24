import KinhinKit
import Observation
import SwiftUI

/// State and actions behind Settings → Sandbox: whether the sandbox users are installed, and their removal.
@MainActor
@Observable
final class SandboxCardModel {
    /// How the users are looked for: reads only, never sudo.
    @ObservationIgnored var probe: @Sendable () async throws -> SandboxUserReadiness = {
        try await SandboxUserReadiness.probe()
    }
    /// Removes the users as root. Injectable so tests never ask for a password.
    @ObservationIgnored var uninstaller: @Sendable () async throws -> Void = {
        _ = try await SandboxUninstall.run()
    }
    /// Asks before the irreversible removal. Injectable so tests never show a modal.
    @ObservationIgnored var confirmUninstall: () -> Bool = {
        AlertKit.confirm(
            title: String(
                localized: "Remove the sandbox users?", bundle: .l10n,
                comment: "Settings → Sandbox uninstall confirmation title"),
            message: String(
                localized:
                    "This removes the kinhin sandbox users (_kinhinsb*), their home directories and their sudoers rule. Strict sandboxed tasks need them until `kinhin sandbox setup` runs again. This cannot be undone.",
                bundle: .l10n, comment: "Settings → Sandbox uninstall confirmation body"),
            confirmTitle: String(
                localized: "Remove them", bundle: .l10n,
                comment: "Settings → Sandbox uninstall confirmation button"),
            style: .warning, destructive: true)
    }

    /// The last probe result; nil until looked for or when the probe cannot tell.
    private(set) var readiness: SandboxUserReadiness?
    /// An uninstall is in flight (the button disables).
    private(set) var busy = false
    /// The last thing the action said.
    var line = StatusLine(text: "")
    @ObservationIgnored private var task: Task<Void, Never>?

    func refresh() async {
        do {
            readiness = try await probe()
        } catch {
            // Only cancellation throws here; the next look probes again.
            readiness = nil
        }
    }

    func uninstall() {
        guard !busy else { return }
        guard confirmUninstall() else { return }
        busy = true
        line = StatusLine(
            text: String(
                localized: "Removing the sandbox users…", bundle: .l10n,
                comment: "Settings → Sandbox uninstall progress line"))
        task = Task { [weak self] in await self?.finishUninstall() }
    }

    private func finishUninstall() async {
        defer { busy = false }
        guard !Task.isCancelled else { return }
        do {
            try await uninstaller()
            await refresh()
            line = StatusLine(
                text: String(
                    localized: "Sandbox users removed", bundle: .l10n, comment: "Sandbox uninstall status"),
                style: .ok)
        } catch {
            await refresh()
            line = StatusLine(
                text: String(
                    localized: "Sandbox uninstall failed: \(error.localizedDescription)", bundle: .l10n,
                    comment: "Sandbox uninstall status"), style: .error)
        }
    }
}
