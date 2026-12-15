import Foundation

/// One sandboxed run's private directory: `work/`, `home/`, `tmp/` and `dd/` are writable by the run; the root, which
/// holds the settings, the script, the secrets, the PATH shims and git's empty template, is not.
///
/// This is used instead of a per-task macOS user. Seatbelt confines reads and writes to these directories and the other
/// runs' directories are unreadable, without the root rights creating a user needs. SwiftPM's and `xcodebuild`'s
/// caches go into `dd/`. What it cannot separate is the per-user Darwin temp directory, which the `xcode` profile needs,
/// so that one is for code you trust.
public struct SandboxTaskDirectory: Sendable, Equatable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public var work: URL { root.appendingPathComponent("work", isDirectory: true) }
    public var home: URL { root.appendingPathComponent("home", isDirectory: true) }
    public var temporary: URL { root.appendingPathComponent("tmp", isDirectory: true) }
    public var derivedData: URL { root.appendingPathComponent("dd", isDirectory: true) }
    public var shims: URL { root.appendingPathComponent("bin", isDirectory: true) }
    /// Empty. `git clone` and `git init` copy their template's hooks into the new repository, which `srt` denies.
    public var gitTemplate: URL { root.appendingPathComponent("git-template", isDirectory: true) }
    /// One owner-only file per secret; the run reads them and cannot change them.
    public var secrets: URL { root.appendingPathComponent(TaskSecretFiles.directoryName, isDirectory: true) }
    public var settingsFile: URL { root.appendingPathComponent("srt.json") }
    public var script: URL { root.appendingPathComponent("run.sh") }
    public var supervisor: URL { root.appendingPathComponent("supervise.sh") }
    /// The two files `SandboxReaper` tells this run's processes by. The second sits beside the run directory, which
    /// the run may not read.
    var insideMarker: URL { root.appendingPathComponent("marker") }
    var outsideMarker: URL { root.deletingLastPathComponent().appendingPathComponent(".outside-marker") }

    /// Creates the directories, readable only by this user.
    public func create() throws {
        for directory in [root, work, home, temporary, derivedData, shims, gitTemplate] {
            try Paths.createPrivateDirectory(directory)
        }
    }

    public func remove() {
        let root = self.root
        TaskSecretFiles.remove(secrets)
        bestEffort("sandbox", "removing \(root.lastPathComponent)") {
            if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
        }
    }
}
