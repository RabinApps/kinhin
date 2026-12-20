import Foundation
import KinhinKit

// Pushing config edits to the daemon (it reloads live, or rebuilds its engine).

@MainActor
extension FleetController {
    /// Config writes (Runtimes pane, Config tab) reach the daemon so the running fleet picks up the change.
    /// Routing-only edits apply live there; anything else restarts its engine, keeping running VMs.
    /// Edits are debounced by `configPush`: a save burst (e.g. a stepper drag) flushes once.
    /// A push that fails to apply is always shown under the status line;
    /// `alertOnFailure` (a save the user just made in the window) also puts up
    /// an alert, since the form they saved from has already said "saved".
    func pushConfigToEngine(alertOnFailure: Bool = true) {
        if alertOnFailure { configPushAlertsOnFailure = true }
        configPush.push()
    }

    /// Toggles `auto_resume:` in config.yaml and pushes the change to the
    /// daemon — the App Intent's entry point, matching what the
    /// Capacity tab's Apply does for the same field. Throws when the config
    /// file is missing or the edited result fails validation (nothing is
    /// written in that case).
    func setAutoResumePolicy(_ on: Bool) async throws {
        try GeneralConfigEditor.apply(.autoResume(on), to: environment.configURL)
        // From Shortcuts, with nobody at the window: no modal, the status line says it.
        pushConfigToEngine(alertOnFailure: false)
    }

    /// One flush of the config push: reload in the daemon, then
    /// say what happened. A failure keeps the fleet on its previous config,
    /// and the user is told so instead of it only reaching the log.
    func applyConfigToEngine() async {
        let alert = configPushAlertsOnFailure
        configPushAlertsOnFailure = false
        var failure: ConfigNotAppliedError?
        do {
            try await service?.reloadConfig()
            setProblem(.configPush, nil)
        } catch is CancellationError {
            // Not a failure: whoever cancelled will push again, and the alert request goes with it.
            if alert { configPushAlertsOnFailure = true }
        } catch let error where setupIncomplete {
            // The wizard writes the config a step at a time; it is checked again when setup ends.
            Log.info("app", "config not applied while setup is unfinished: \(error.localizedDescription)")
        } catch {
            let notApplied = ConfigNotAppliedError(reason: error.localizedDescription)
            setProblem(.configPush, notApplied.localizedDescription)
            if alert { failure = notApplied } else { Log.warn("app", notApplied.localizedDescription) }
        }
        await refresh()
        if let failure {
            AlertKit.present(
                error: failure,
                title: String(
                    localized: "Config change not applied", bundle: .l10n,
                    comment: "Alert title when a saved config edit couldn't be applied to the running fleet"))
        }
    }
}

/// A saved config edit the running fleet didn't take: says why, and that the
/// previous config is still in effect.
struct ConfigNotAppliedError: LocalizedError {
    let reason: String

    var errorDescription: String? {
        String(
            localized:
                "Your config change was saved but couldn't be applied: \(reason). The fleet is still using the previous config.",
            bundle: .l10n, comment: "Alert and status line when a config edit can't reach the fleet; %@ is the reason")
    }
}
