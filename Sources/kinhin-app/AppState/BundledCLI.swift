import Foundation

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

    /// A disk image or a translocated app (opened from where it was downloaded) is read-only and goes away, so
    /// nothing may be pointed into it.
    static func isOnReadOnlyVolume(_ url: URL) -> Bool {
        // A volume that can't say is treated as writable: the link or LaunchAgent step reports its own failure.
        (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
    }
}
