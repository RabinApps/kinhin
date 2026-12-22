import Foundation
import KinhinKit

/// The CLI shipped inside kinhin.app (`Contents/Resources/bin/kinhin`): what installs the daemon and what the command
/// line link points at. Searching PATH instead fails after a DMG install and can pick up another copy.
enum BundledCLI {
    /// nil when this process is not an app bundle that carries the CLI (`swift run`, tests).
    static var url: URL? { Bundle.main.url(forResource: "kinhin", withExtension: nil, subdirectory: "bin") }

    /// The binary that runs `kinhin daemon …`. `search` (PATH and the usual folders) is used only outside a bundle:
    /// inside one, a missing CLI is a broken app, not a reason to run another copy.
    static func daemonInstaller(bundled: URL?, isBundledApp: Bool, search: () -> String?) -> String? {
        if let bundled { return bundled.path }
        return isBundledApp ? nil : search()
    }

    /// Nothing may be pointed into a disk image or a translocated app (`Daemon.isOnReadOnlyVolume`).
    static func isOnReadOnlyVolume(_ url: URL) -> Bool { Daemon.isOnReadOnlyVolume(url) }
}
