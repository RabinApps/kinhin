import AppKit
import KinhinKit

// MARK: - MainTabsWindowDelegate

@MainActor
extension AppDelegate: MainTabsWindowDelegate, NSMenuItemValidation, NSMenuDelegate {
    // MARK: - NSMenuDelegate

    /// An open menu shows live fleet data (CPU/RAM included): poll at the
    /// fast cadence while it is up.
    func menuWillOpen(_ menu: NSMenu) {
        fleet.setMenuOpen(true)
        refreshTaskMenu()
    }

    func menuDidClose(_ menu: NSMenu) { fleet.setMenuOpen(false) }

    func openLogsFolder() { openLogs() }

    func openConfig() {
        // Open the config file in the user's editor; no file copy, no editor session.
        NSWorkspace.shared.open(Paths.config)
    }

    func launchModeChanged(_ mode: LaunchMode) {
        applyActivationPolicy()
        // Match the status item to the mode without touching a status item
        // that is already installed (or removed).
        if mode.showsStatusItem && statusItem == nil {
            installStatusItem()
        } else if !mode.showsStatusItem, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
            menu = nil
        }
    }

    /// The Settings toggle: `WindowModels` shows a failure and puts the toggle back to the real state.
    func launchAtLoginChanged(_ enabled: Bool) throws {
        try LaunchAtLoginService.apply(enabled: enabled)
    }

    func mainTabsWindowWillClose() {
        isMainWindowVisible = false
        applyActivationPolicy()
        if shouldQuitOnMainWindowClose(launchMode: AppPreferences.launchMode) {
            quit()
        }
    }

    /// "Reset kinhin…" wiped the chosen scope. Config-scoped resets also
    /// cleared the launch-at-login preference: remove the system registration
    /// to match. Then re-bootstrap — with the config gone the wizard comes
    /// back; a daemon-scoped reset just re-probes without forcing a window.
    func resetFinished(scope: ResetScope) {
        if scope != .daemon {
            do {
                try LaunchAtLoginService.apply(enabled: false)
            } catch {
                // The reset cleared the preference; a login item left behind would reopen kinhin anyway.
                AlertKit.present(error: error, title: LaunchAtLoginService.alertTitle)
            }
        }
        if scope.includesConfig {
            fleet.service = nil
            fleet.setProblem(.configPush, nil)
        }
        Task {
            // A daemon reset removed the daemon on purpose: don't put it back now.
            await bootstrapFleet(reopenSetupOnFailure: scope != .daemon, installs: scope != .daemon)
        }
    }

    /// The setup checklist's Start Fleet was pressed: connect the daemon with the now-complete config and hand the
    /// window back to the Fleet tab.
    func setupTabFinished() {
        Task { await finishSetup() }
    }

    func finishSetup() async {
        setupIncomplete = false
        fleet.service = nil
        let connection = await bootstrapFleet(reopenSetupOnFailure: false)
        guard connection == .attached else {
            // Not ready after all: say why instead of silently resetting the
            // wizard (the old behavior looked like "Start fleet does nothing").
            AlertKit.notice(
                String(
                    localized: "kinhin can't start the fleet yet", bundle: .l10n,
                    comment: "Alert title when Start Fleet is pressed before setup finished"),
                // The connection's own reason (config unreadable, daemon not
                // installed) beats the generic checklist hint.
                fleet.problems[.daemon] ?? fleet.problems[.launch]
                    ?? String(
                        localized:
                            "Connect a forge and choose where jobs run, then try again. The wizard is shown again.",
                        bundle: .l10n, comment: "Alert body when Start Fleet is pressed before setup finished")
            )
            if connection == .needsSetup { mainController?.tabs.showSetup() }
            return
        }
        // A daemon that was already running may still hold the config from before setup.
        await fleet.applyConfigToEngine()
        // "Start fleet" means start it.
        startFleet()
    }
}
