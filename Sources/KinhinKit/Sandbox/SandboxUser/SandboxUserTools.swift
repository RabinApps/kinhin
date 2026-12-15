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
                let sticky = item.kind == .directory && item.mode & 0o1000 != 0
                let poolWrites = accounts.contains {
                    item.owner == $0.uid || (item.group == $0.gid && item.mode & 0o020 != 0)
                }
                if poolWrites || (item.mode & 0o002 != 0 && !sticky) {
                    return "\(walked) can be written by the sandbox users"
                }
            }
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
            if let why = problem(with: path, accounts: accounts) {
                throw SandboxError.separateUser(
                    "\(why). The sandbox users need Node, ripgrep and srt installed system-wide")
            }
        }
        return tools
    }
}
