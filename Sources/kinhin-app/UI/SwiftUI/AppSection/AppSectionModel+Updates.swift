import Foundation
import KinhinKit

// The update card: what it says, and its button.

@MainActor
extension AppSectionModel {
    /// What the update card says, and whether its button can be pressed.
    var updateText: String {
        let current = kinhinVersion.current
        switch updateState {
        case .idle(let lastChecked):
            if let stamp = Self.stamp(lastChecked) {
                return String(
                    localized: "kinhin \(current) — last checked \(stamp)", bundle: .l10n,
                    comment: "Settings → App update status; the version, then the date of the last check")
            }
            return String(
                localized: "kinhin \(current)", bundle: .l10n,
                comment: "Settings → App update status; %@ is the version")
        case .checking:
            return String(
                localized: "kinhin \(current) — checking…", bundle: .l10n,
                comment: "Settings → App update status; %@ is the version")
        case .upToDate(let lastChecked):
            if let stamp = Self.stamp(lastChecked) {
                return String(
                    localized: "kinhin \(current) is up to date — last checked \(stamp)", bundle: .l10n,
                    comment: "Settings → App update status; the version, then the date of the last check")
            }
            return String(
                localized: "kinhin \(current) is up to date", bundle: .l10n,
                comment: "Settings → App update status; %@ is the version")
        case .available(let newVersion):
            return String(
                localized: "Update available — kinhin \(newVersion) (you have \(current)).", bundle: .l10n,
                comment: "Settings → App update status; the new version, then the installed one")
        case .failed(let message):
            return String(
                localized: "Update check failed: \(message)", bundle: .l10n,
                comment: "Settings → App update status; %@ is the reason")
        }
    }

    /// The card's button: opens Sparkle's check, which offers the install when a release is waiting.
    func updateButtonClicked() { updates.checkForUpdates() }

    var updateButtonTitle: String {
        if case .available = updateState {
            return String(localized: "Install Update…", bundle: .l10n, comment: "Settings → App button")
        }
        return String(localized: "Check for Updates…", bundle: .l10n, comment: "Settings → App button")
    }

    var updateButtonEnabled: Bool {
        if case .checking = updateState { return false }
        return true
    }

    /// The localized date of the last check, or nil when there was none yet.
    private static func stamp(_ date: Date?) -> String? {
        guard let date, date > .distantPast else { return nil }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
