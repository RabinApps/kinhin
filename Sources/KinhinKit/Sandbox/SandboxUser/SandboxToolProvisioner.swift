import Foundation

/// Provisions Node, ripgrep and `srt` into a system-wide directory the sandbox users can read, so
/// `kinhin sandbox install` (and the app's setup button) do not depend on the user running the
/// documented Homebrew/npm commands by hand. Everything is copied as real files (never symlinks into
/// a home directory), because the sandbox users cannot read the installing user's home.
public struct SandboxToolProvisioner {
    public struct Paths {
        public var systemBin: String
        public var systemNodeModules: String
        public init(systemBin: String = "/usr/local/bin", systemNodeModules: String = "/usr/local/lib/node_modules") {
            self.systemBin = systemBin
            self.systemNodeModules = systemNodeModules
        }
    }

    public var paths: Paths
    /// Candidate directories searched for an already-installed tool, beyond `PATH`.
    public var extraDirectories: [String]
    public var fileManager: FileManager
    public var shell: any ShellRunning

    public init(
        paths: Paths = Paths(),
        extraDirectories: [String] = [],
        fileManager: FileManager = .default,
        shell: any ShellRunning = Shell()
    ) {
        self.paths = paths
        self.extraDirectories = extraDirectories
        self.fileManager = fileManager
        self.shell = shell
    }

    /// Every candidate directory the provisioner searches, system first then `PATH` then extras.
    public var searchDirectories: [String] {
        var dirs: [String] = [paths.systemBin, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            dirs += path.split(separator: ":").map(String.init)
        }
        dirs += extraDirectories
        // Common user-level installs that `sudo`'s sanitized PATH drops.
        let sudoHome = ProcessInfo.processInfo.environment["SUDO_USER"]
            .flatMap { getpwnam($0)?.pointee.pw_dir.map { String(cString: $0) } }
        if let home = ProcessInfo.processInfo.environment["HOME"] ?? sudoHome {
            dirs += [
                "\(home)/.homebrew/bin",
                "\(home)/.n/bin",
                "\(home)/.npm-global/bin",
                "\(home)/.local/bin",
            ]
        }
        // de-duplicate while preserving order
        var seen = Set<String>()
        return dirs.filter { seen.insert($0).inserted }
    }

    /// Locate a binary by name in the search directories.
    public func locate(_ name: String) -> String? {
        searchDirectories.map { "\($0)/\(name)" }.first { fileManager.isExecutableFile(atPath: $0) }
    }

    /// Provision all three tools. Returns the system-wide paths.
    public func provision() throws -> SandboxRequirements.Tools {
        let nodeSrc = try require("node")
        let rgSrc = try require("rg")
        let srtSrc = try require("srt")

        let bin = paths.systemBin
        try fileManager.createDirectory(atPath: bin, withIntermediateDirectories: true)

        let nodeDst = "\(bin)/node"
        let rgDst = "\(bin)/rg"
        if nodeSrc != nodeDst { try copyBinary(from: nodeSrc, to: nodeDst) }
        if rgSrc != rgDst { try copyBinary(from: rgSrc, to: rgDst) }

        // srt is a Node script that lives in a package; copy the whole package so its
        // relative imports and package.json resolve for the sandbox users.
        let srtPackageSrc = packageDirectory(containing: srtSrc)
        let srtPackageDst = "\(paths.systemNodeModules)/@anthropic-ai/sandbox-runtime"
        if srtPackageSrc != srtPackageDst {
            if fileManager.fileExists(atPath: srtPackageDst) {
                try fileManager.removeItem(atPath: srtPackageDst)
            }
            let anthropicDir = "\(paths.systemNodeModules)/@anthropic-ai"
            try fileManager.createDirectory(atPath: anthropicDir, withIntermediateDirectories: true)
            try fileManager.copyItem(atPath: srtPackageSrc, toPath: srtPackageDst)
        }
        let srtEntry = "\(srtPackageDst)/dist/cli.js"
        let srtDst = "\(bin)/srt"
        // replace any existing file/symlink
        if fileManager.fileExists(atPath: srtDst) || (try? fileManager.attributesOfItem(atPath: srtDst)) != nil {
            // Best-effort removal of a stale link/file; createSymbolicLink fails below if it survives.
            try? fileManager.removeItem(atPath: srtDst)
        }
        try fileManager.createSymbolicLink(atPath: srtDst, withDestinationPath: srtEntry)

        return SandboxRequirements.Tools(node: nodeDst, ripgrep: rgDst, srt: srtDst)
    }

    private func require(_ name: String) throws -> String {
        guard let path = locate(name) else {
            let hint =
                "brew install node ripgrep && npm install -g "
                + "@anthropic-ai/sandbox-runtime@\(SandboxRequirements.srtVersion)"
            throw SandboxError.requirement("\(name) is not installed; install it first (\(hint))")
        }
        return path
    }

    private func copyBinary(from src: String, to dst: String) throws {
        if fileManager.fileExists(atPath: dst) {
            try fileManager.removeItem(atPath: dst)
        }
        try fileManager.copyItem(atPath: src, toPath: dst)
        // ensure executable
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dst)
    }

    /// The directory containing package.json for the package that holds `srt`.
    private func packageDirectory(containing srt: String) -> String {
        var dir = URL(fileURLWithPath: srt).resolvingSymlinksInPath().deletingLastPathComponent()
        while dir.path != "/" {
            if fileManager.fileExists(atPath: dir.appendingPathComponent("package.json").path) {
                return dir.path
            }
            dir.deleteLastPathComponent()
        }
        return URL(fileURLWithPath: srt).deletingLastPathComponent().path
    }
}
