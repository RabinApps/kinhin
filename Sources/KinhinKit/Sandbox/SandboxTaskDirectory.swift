import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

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
    /// macOS: starts `srt` with kinhin's own Seatbelt rules added.
    public var launcher: URL { root.appendingPathComponent("launch.mjs") }
    /// The two files `SandboxReaper` tells this run's processes by. The second sits beside the run directory, which
    /// the run may not read.
    var insideMarker: URL { root.appendingPathComponent("marker") }
    var outsideMarker: URL { root.deletingLastPathComponent().appendingPathComponent(".outside-marker") }

    /// Linux: where `srt` keeps its proxy's sockets. Not inside `root`: a socket path holds about 100 characters, and a
    /// home folder can use most of them. The name follows from `root`, so a sweep finds it too.
    var sockets: URL {
        let digest = SHA256.hash(data: Data(root.path.utf8)).map { String(format: "%02x", $0) }.joined()
        return URL(fileURLWithPath: "/tmp/kinhin-\(digest.prefix(16))", isDirectory: true)
    }

    /// Fails when the folder exists, so nobody can have prepared it.
    func createSockets() throws {
        try FileManager.default.createDirectory(
            at: sockets, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    }

    func removeSockets() {
        let sockets = self.sockets
        bestEffort("sandbox", "removing \(sockets.lastPathComponent)") {
            if FileManager.default.fileExists(atPath: sockets.path) { try FileManager.default.removeItem(at: sockets) }
        }
    }

    /// What a run reads and may not write. Named one by one for bubblewrap, which mounts a readable folder over the
    /// writable ones inside it; Seatbelt takes `root`.
    var readOnlyParts: [URL] { [script, secrets, shims, gitTemplate, sockets] }

    /// Creates the directories, readable only by this user.
    public func create() throws {
        for directory in [root, work, home, temporary, derivedData, shims, gitTemplate] {
            try Paths.createPrivateDirectory(directory)
        }
    }

    public func remove() {
        let root = self.root
        TaskSecretFiles.remove(secrets)
        removeSockets()
        bestEffort("sandbox", "removing \(root.lastPathComponent)") { try RunDirectory.remove(root) }
    }
}
