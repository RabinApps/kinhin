import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// Where the sandbox users can reach Node, ripgrep and `srt`. They cannot read the installing user's home, so only
/// a system-wide installation works: nvm, mise, fnm, `n` or a Homebrew under `~` does not.
struct SandboxUserTools: Sendable {
    static let systemDirectories = [
        "/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
    ]

    /// Where the sandbox cannot read, and where a pool user could not be given a path anyway.
    static let unreachableFolders = [
        "/Users/", "/Volumes/", "/tmp/", "/private/tmp/", "/var/folders/", "/private/var/folders/",
    ]

    /// `stat`, following links.
    var item: @Sendable (String) -> SandboxFileItem?
    var resolve: @Sendable (String) -> String
    var unreachable = Self.unreachableFolders
    /// The names in a folder, empty for one that cannot be listed.
    var entries: @Sendable (String) -> [String] = {
        // What cannot be listed cannot be imported either.
        (try? FileManager.default.contentsOfDirectory(atPath: $0)) ?? []
    }
    /// Files and folders looked at in the package of `srt`, which has about a thousand.
    var packageLimit = 20_000

    static let live = SandboxUserTools(
        item: { path in
            var info = stat()
            guard stat(path, &info) == 0 else { return nil }
            let type = info.st_mode & S_IFMT
            return SandboxFileItem(
                kind: type == S_IFREG ? .file : type == S_IFDIR ? .directory : .other, owner: info.st_uid,
                group: info.st_gid, mode: UInt16(info.st_mode & 0o7777))
        },
        resolve: { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path })

    static func locate(_ name: String) -> String? {
        systemDirectories.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Why a sandbox user cannot safely use the program at `path`, nil when it can. A file or folder that any user,
    /// or the pool itself, can write is refused: a run could change what the next one, or you, would start.
    func problem(with path: String, accounts: [SandboxUserAccount]) -> String? {
        let resolved = resolve(path)
        for candidate in [path, resolved] {
            if unreachable.contains(where: { candidate.hasPrefix($0) }) {
                return "\(candidate) is in a folder the sandbox users cannot read"
            }
            var walked = ""
            let parts = candidate.split(separator: "/")
            for (position, part) in parts.enumerated() {
                walked += "/\(part)"
                guard let item = item(walked) else { return "\(walked) cannot be examined" }
                let isLast = position == parts.count - 1
                if item.mode & (isLast ? 0o004 : 0o001) == 0 {
                    return "\(walked) is not open to other users"
                }
                if Self.isWritable(item, accounts) { return "\(walked) can be written by the sandbox users" }
            }
        }
        return nil
    }

    private static func isWritable(_ item: SandboxFileItem, _ accounts: [SandboxUserAccount]) -> Bool {
        let sticky = item.kind == .directory && item.mode & 0o1000 != 0
        let poolWrites = accounts.contains {
            item.owner == $0.uid || (item.group == $0.gid && item.mode & 0o020 != 0)
        }
        return poolWrites || (item.mode & 0o002 != 0 && !sticky)
    }

    /// As `problem(with:)`, for a script that imports files of its package: those are code a run starts too, outside
    /// its sandbox. Looks at everything in the package, and at where a link out of it leads.
    func problem(withPackageOf script: String, accounts: [SandboxUserAccount]) -> String? {
        if let why = problem(with: script, accounts: accounts) { return why }
        guard let package = package(containing: resolve(script)) else { return nil }
        var pending = [package]
        var seen = 0
        while let folder = pending.popLast() {
            for name in entries(folder) {
                seen += 1
                guard seen <= packageLimit else { return "\(package) holds too many files to check" }
                let path = "\(folder)/\(name)"
                // A link that leads nowhere is nothing to import.
                guard let item = item(path) else { continue }
                if Self.isWritable(item, accounts) { return "\(path) can be written by the sandbox users" }
                let target = resolve(path)
                if target != path {
                    // A link within the package leads to something looked at anyway.
                    if !target.hasPrefix("\(package)/"), let why = problem(with: target, accounts: accounts) {
                        return why
                    }
                } else if item.kind == .directory {
                    pending.append(path)
                }
            }
        }
        return nil
    }

    /// The nearest folder above `script` with a `package.json`.
    private func package(containing script: String) -> String? {
        var folder = URL(fileURLWithPath: script).deletingLastPathComponent()
        while folder.path != "/" {
            if item(folder.appendingPathComponent("package.json").path) != nil { return folder.path }
            folder.deleteLastPathComponent()
        }
        return nil
    }

    /// The tools a run uses, or the reason there are none.
    func resolveTools(
        _ requirements: SandboxRequirements, accounts: [SandboxUserAccount]
    ) async throws -> SandboxRequirements.Tools {
        let tools: SandboxRequirements.Tools
        do {
            tools = try await requirements.resolve()
        } catch let error as SandboxError {
            throw SandboxError.separateUser(
                "the sandbox users need Node, ripgrep and srt installed system-wide (in /usr/local or "
                    + "/opt/homebrew, not under your home): \(error.localizedDescription)")
        }
        for path in [tools.node, tools.ripgrep, tools.srt] {
            let why =
                path == tools.srt
                ? problem(withPackageOf: path, accounts: accounts) : problem(with: path, accounts: accounts)
            if let why {
                throw SandboxError.separateUser(
                    "\(why). The sandbox users need Node, ripgrep and srt installed system-wide")
            }
        }
        return tools
    }
}
