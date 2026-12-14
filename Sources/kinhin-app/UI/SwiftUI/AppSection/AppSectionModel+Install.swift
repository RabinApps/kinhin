import KinhinKit

/// What Settings says about the command line tool and about an update waiting for the fleet.
extension AppSectionModel {
    // MARK: - Command line tool

    var commandLineTitle: String {
        switch commandLineState {
        case .installed:
            return String(localized: "Installed", bundle: .l10n, comment: "Settings → Command line tool row title")
        case .otherCopy:
            return String(
                localized: "Points to another copy of kinhin", bundle: .l10n,
                comment: "Settings → Command line tool row title")
        case .foreign:
            return String(
                localized: "Another kinhin is already installed", bundle: .l10n,
                comment: "Settings → Command line tool row title")
        case .notBundled, .needsMove, .notInstalled, .noWritableDirectory:
            return String(
                localized: "Not installed", bundle: .l10n, comment: "Settings → Command line tool row title")
        }
    }

    var commandLineDetail: String {
        switch commandLineState {
        case .installed(let link, _), .otherCopy(let link):
            return link
        case .foreign(let path, let source?):
            return String(
                localized: "\(path) (\(source)). kinhin leaves it as it is.", bundle: .l10n,
                comment: "Settings → Command line tool; a file path, then who installed it (brew formula, npm)")
        case .foreign(let path, nil):
            return String(
                localized: "\(path). kinhin leaves it as it is.", bundle: .l10n,
                comment: "Settings → Command line tool; %@ is a file path")
        case .notInstalled(let directory):
            return String(
                localized: "Links the command into \(directory).", bundle: .l10n,
                comment: "Settings → Command line tool; %@ is a folder path")
        case .noWritableDirectory:
            return String(
                localized: "No writable folder: /opt/homebrew/bin, /usr/local/bin or ~/.local/bin.", bundle: .l10n,
                comment: "Settings → Command line tool; the paths stay verbatim")
        case .notBundled:
            return String(
                localized: "Available in the installed kinhin.app.", bundle: .l10n,
                comment: "Settings → Command line tool, when running unbundled")
        case .needsMove:
            return String(
                localized: "Move kinhin to your Applications folder first.", bundle: .l10n,
                comment: "Settings → Command line tool, when the app runs from a disk image or download location")
        }
    }

    /// nil when there is nothing to press.
    var commandLineButtonTitle: String? {
        switch commandLineState {
        case .notInstalled:
            return String(
                localized: "Install command line tool", bundle: .l10n, comment: "Settings → Command line tool button")
        case .otherCopy:
            return String(
                localized: "Use this copy", bundle: .l10n,
                comment: "Settings → Command line tool button: repoint the link at this app")
        case .installed, .foreign, .notBundled, .needsMove, .noWritableDirectory:
            return nil
        }
    }

    /// The PATH hint, for a link in the one folder shells may not search.
    var commandLineShowsPathHint: Bool {
        if case .installed(_, inLocalBin: true) = commandLineState { return true }
        return false
    }

    // MARK: - Update waiting for the fleet

    var updateWaitTitle: String {
        String(
            localized: "kinhin \(updates.wait?.version ?? "") is waiting to restart", bundle: .l10n,
            comment: "Settings → Updates while an update waits for running jobs; %@ is the new version")
    }

    var updateWaitLines: [String] {
        guard let blockers = updates.wait?.blockers else {
            return [
                String(
                    localized: "Checking that no job is running…", bundle: .l10n,
                    comment: "Settings → Updates while confirming the fleet is idle before updating")
            ]
        }
        var lines: [String] = []
        if blockers.jobs > 0 {
            lines.append(
                String(
                    localized: "\(blockers.jobs) jobs still running", bundle: .l10n,
                    comment: "Settings → Updates waiting; plural by jobs"))
        }
        if blockers.starting > 0 {
            lines.append(
                String(
                    localized: "\(blockers.starting) instances still starting", bundle: .l10n,
                    comment: "Settings → Updates waiting; plural by instances"))
        }
        return lines
    }
}
