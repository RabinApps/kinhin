import Foundation
import KinhinKit

// The "Start the fleet at login" switch: `autostart:` in config.yaml.

@MainActor
extension AppSectionModel {
    private var configURL: URL { fleetController?.environment.configURL ?? Paths.config }

    /// Reads `autostart:` again. An unreadable config keeps what the switch shows.
    func refreshAutoStart() {
        do {
            autoStartFleet = try GeneralConfigEditor.autostartSetting(at: configURL) ?? true
        } catch {
            Log.debug("app", "could not read autostart: \(error.localizedDescription)")
        }
    }

    /// Writes `autostart:`; only the daemon's next start reads it, so nothing restarts now.
    func setAutoStartFleet(_ enabled: Bool) {
        do {
            try GeneralConfigEditor.apply(.autostart(enabled), to: configURL)
            autoStartFleet = enabled
        } catch {
            AlertKit.present(
                error: ConfigNotAppliedError(reason: error.localizedDescription),
                title: String(
                    localized: "Config change not applied", bundle: .l10n,
                    comment: "Alert title when a saved config edit couldn't be applied to the running fleet"))
        }
    }
}
