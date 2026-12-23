import Foundation

/// Provisions Node, ripgrep and `srt` into a system-wide directory the sandbox users can read, so
/// `kinhin sandbox install` (and the app's setup button) do not depend on the user running the
/// documented Homebrew/npm commands by hand. Everything is copied as real files (never symlinks into
/// a home directory), because the sandbox users cannot read the installing user's home.
///
/// It runs as root and looks in folders the installing user controls, so it runs nothing it finds and opens and writes
/// files only through `SandboxToolFiles`.
public struct SandboxToolProvisioner {
    public struct Paths {
        public var systemBin: String
        public var systemNodeModules: String
        public init(systemBin: String = "/usr/local/bin", systemNodeModules: String = "/usr/local/lib/node_modules") {
            self.systemBin = systemBin
            self.systemNodeModules = systemNodeModules
        }

        var srtPackage: String { "\(systemNodeModules)/\(SandboxToolProvisioner.srtPackage)" }
    }

    /// What is done about one tool.
    public enum Step: Equatable, Sendable {
        /// The sandbox users can run it where it is.
        case keep(name: String, path: String)
        case copyProgram(name: String, from: String, to: String)
        /// The whole package, and a link to its program at `link`.
        case copyPackage(from: String, to: String, link: String)

        /// What `--dry-run` prints.
        public var description: String {
            switch self {
            case .keep(let name, let path): return "keep \(name) at \(path)"
            case .copyProgram(_, let from, let to): return "copy \(from) to \(to) (owner 0:0, mode 0755)"
            case .copyPackage(let from, let to, let link):
                return "copy the folder \(from) to \(to) (owner 0:0) and link \(link) to its dist/cli.js"
            }
        }
    }

    static let srtPackage = "@anthropic-ai/sandbox-runtime"
    private static let srtEntry = "dist/cli.js"

    public var paths: Paths
    /// Where an installed tool is looked for, in order.
    public var searchDirectories: [String]
    /// Whether the sandbox users find and can run the tool at this path as it is.
    var isUsable: (String) -> Bool
    var files: SandboxToolFiles

    /// `installer` is the user the tools are provisioned for: nothing that user could not read is copied.
    public init(installer: UInt32, paths: Paths = Paths(), searchDirectories: [String]? = nil) {
        self.init(
            paths: paths, searchDirectories: searchDirectories ?? Self.defaultSearchDirectories(paths),
            files: SandboxToolFiles(installer: installer),
            isUsable: { path in
                let tools = SandboxUserTools.live
                guard tools.problem(with: path, accounts: []) == nil,
                    SandboxUserTools.systemDirectories.contains((path as NSString).deletingLastPathComponent)
                else { return false }
                return (path as NSString).lastPathComponent != "srt"
                    || tools.problem(withPackageOf: path, accounts: []) == nil
            })
    }

    init(
        paths: Paths, searchDirectories: [String], files: SandboxToolFiles, isUsable: @escaping (String) -> Bool
    ) {
        self.paths = paths
        self.searchDirectories = searchDirectories
        self.files = files
        self.isUsable = isUsable
    }

    /// System first, then `PATH`, then common user-level installs.
    static func defaultSearchDirectories(
        _ paths: Paths, environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String] {
        var dirs: [String] = [paths.systemBin, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        if let path = environment["PATH"] {
            // A relative entry would be looked up in whatever folder the command was started from.
            dirs += path.split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
        }
        // Common user-level installs that `sudo`'s sanitized PATH drops.
        let sudoHome = environment["SUDO_USER"]
            .flatMap { getpwnam($0)?.pointee.pw_dir.map { String(cString: $0) } }
        if let home = environment["HOME"] ?? sudoHome {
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
        searchDirectories.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// What `provision` would do. Changes nothing.
    ///
    /// Without `verify` a tool the sandbox users can already run is kept. With `verify` every tool is copied again from
    /// a source outside `systemBin`, so the installed copies are checked against their sources; a tool with no such
    /// source is an error, never a silent keep.
    public func plan(verify: Bool = false) throws -> [Step] {
        let node = try program("node", verify: verify)
        let ripgrep = try program("rg", verify: verify)
        let srt = try require("srt", verify: verify)
        guard verify || !isUsable(srt) else { return [node, ripgrep, .keep(name: "srt", path: srt)] }
        let package = try package(containing: srt)
        // Asked of a package that is the installed one itself, there is no other copy to check it against.
        guard package != paths.srtPackage else { return [node, ripgrep, .keep(name: "srt", path: srt)] }
        return [
            node, ripgrep,
            .copyPackage(from: package, to: paths.srtPackage, link: "\(paths.systemBin)/srt"),
        ]
    }

    /// What `provision` did.
    public struct Result: Equatable, Sendable {
        public var tools: SandboxRequirements.Tools
        /// Whether anything was copied, not only kept.
        public var copied: Bool
        /// True when `srt`'s package was kept without its full check (a copy of it, read back against its source).
        /// `verify` runs that check.
        public var fullCheckSkipped: Bool
    }

    /// Provision all three tools. Returns the system-wide paths.
    public func provision() throws -> SandboxRequirements.Tools {
        try provision(verify: false).tools
    }

    /// Provision all three tools, with what was done. See `plan(verify:)`.
    public func provision(verify: Bool) throws -> Result {
        let steps = try plan(verify: verify)
        var placed: [String] = []
        for step in steps {
            switch step {
            case .keep(_, let path): placed.append(path)
            case .copyProgram(let name, let from, let to):
                let source = try checkedProgram(name, at: from)
                try files.place(source, as: name, in: try files.destination(paths.systemBin))
                placed.append(to)
            case .copyPackage(let from, let to, let link):
                let scope = try files.destination((to as NSString).deletingLastPathComponent)
                let source = try files.sourceFolder(from)
                try files.placeTree(source, as: (to as NSString).lastPathComponent, in: scope) { copy in
                    // Asked of the copy: what is at `from` may have changed since the plan.
                    guard Self.isSrt(copy, files) else { throw SandboxToolFiles.refused("\(from) is not srt") }
                }
                try files.placeLink(
                    to: "\(to)/\(Self.srtEntry)", as: "srt", in: try files.destination(paths.systemBin))
                placed.append(link)
            }
        }
        let tools = SandboxRequirements.Tools(node: placed[0], ripgrep: placed[1], srt: placed[2])
        let copied = steps.contains { step in
            if case .keep = step { return false }
            return true
        }
        let srtKept = steps.contains { step in
            if case .keep(name: "srt", _) = step { return true }
            return false
        }
        return Result(tools: tools, copied: copied, fullCheckSkipped: !verify && srtKept)
    }

    private func program(_ name: String, verify: Bool) throws -> Step {
        let path = try require(name, verify: verify)
        let to = "\(paths.systemBin)/\(name)"
        guard verify || !isUsable(path) else { return .keep(name: name, path: path) }
        let from = try SandboxToolFiles.resolved(path)
        // Asked of the installed program itself, there is no other copy to check it against.
        guard from != to else { return .keep(name: name, path: path) }
        _ = try checkedProgram(name, at: path)
        return .copyProgram(name: name, from: from, to: to)
    }

    private func checkedProgram(_ name: String, at path: String) throws -> SandboxToolFiles.Handle {
        let (file, real) = try files.source(path)
        let libraries = SandboxToolLibraries.foreign(in: file)
        guard libraries.isEmpty else {
            throw SandboxError.requirement(
                "\(real) needs \(libraries.joined(separator: ", ")), which a copy of it would not have; "
                    + "install \(name) system-wide (\(SandboxUserStatus.toolsInstallCommand))")
        }
        return file
    }

    /// The tool's path. With `verify` the folder of the installed copies is not searched: a copy is only ever checked
    /// against a source elsewhere.
    private func require(_ name: String, verify: Bool = false) throws -> String {
        let folders = verify ? searchDirectories.filter { $0 != paths.systemBin } : searchDirectories
        let found = folders.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let path = found else {
            let hint =
                "brew install node ripgrep && npm install -g "
                + "\(Self.srtPackage)@\(SandboxRequirements.srtVersion)"
            throw SandboxError.requirement("\(name) is not installed; install it first (\(hint))")
        }
        return path
    }

    /// The package that holds `srt`. A folder that is not named as that package is not taken for it: a wrapper script
    /// in `~/.local/bin`, below a home folder with a `package.json`, would have that whole home copied.
    private func package(containing srt: String) throws -> String {
        let real = try SandboxToolFiles.resolved(srt)
        var directory = (real as NSString).deletingLastPathComponent
        while directory != "/" {
            let folder = try files.sourceFolder(directory)
            if Self.isSrt(folder, files) { return directory }
            directory = (directory as NSString).deletingLastPathComponent
        }
        throw SandboxError.requirement("\(real) is not in the package \(Self.srtPackage)")
    }

    private static func isSrt(_ folder: SandboxToolFiles.Handle, _ files: SandboxToolFiles) -> Bool {
        struct Manifest: Decodable { var name: String? }
        // A manifest that is missing or cannot be read is not that package's.
        guard let data = try? files.read("package.json", in: folder) else { return false }
        // Nor is one that does not parse.
        return (try? JSONDecoder().decode(Manifest.self, from: data))?.name == srtPackage
    }
}
