import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// A local account record. A field is nil when the record lacks it (an install cut off half way).
public struct SandboxAccountRecord: Sendable, Equatable {
    public var uid: UInt32?
    public var gid: UInt32?
    public var home: String?

    public init(uid: UInt32?, gid: UInt32?, home: String?) {
        self.uid = uid
        self.gid = gid
        self.home = home
    }
}

/// One file or directory, as `lstat` sees it.
public struct SandboxFileItem: Sendable, Equatable {
    public enum Kind: Sendable, Equatable { case file, directory, other }

    public var kind: Kind
    public var owner: UInt32
    public var group: UInt32
    public var mode: UInt16

    public init(kind: Kind, owner: UInt32, group: UInt32, mode: UInt16) {
        self.kind = kind
        self.owner = owner
        self.group = group
        self.mode = mode
    }
}

/// Everything `install`, `uninstall` and `status` read from or change on this Mac, so they are tested against a fake
/// and never need root there. Only `perform` changes anything, and it needs root.
public protocol SandboxUserSystem: Sendable {
    /// The local account of this name, nil when there is none. Throws when it cannot be told.
    func userRecord(_ name: String) throws -> SandboxAccountRecord?
    /// The local group's id, nil when there is no such group.
    func groupID(_ name: String) throws -> UInt32?
    /// Whether any account or group, local or not, has this id.
    func isIDTaken(_ id: UInt32) -> Bool
    /// The users of this group besides `primary` ones: the names its record lists.
    func groupMembers(_ name: String) throws -> [String]
    func item(at path: String) -> SandboxFileItem?
    /// The entries of a directory, empty when there is none.
    func entries(of directory: String) -> [String]
    func read(_ path: String) throws -> Data
    func perform(_ step: SandboxInstallStep) throws
}

/// One privileged action of `install` or `uninstall`. `--dry-run` prints `description`; the live system runs
/// `commands`, so the two cannot differ.
public enum SandboxInstallStep: Sendable, Equatable {
    case directory(path: String, owner: UInt32, group: UInt32, mode: UInt16)
    /// An empty root-only file made only if nothing is at `path` (`O_EXCL`), so two callers cannot both take it.
    case claim(path: String)
    /// Written beside the target and renamed over it.
    case file(path: String, contents: String, owner: UInt32, group: UInt32, mode: UInt16)
    /// As `file` (root, 0440), checked with `visudo -cf` before it is put in place.
    case sudoers(path: String, contents: String)
    case createGroup(name: String, gid: UInt32)
    case createUser(name: String, uid: UInt32, gid: UInt32, home: String)
    case killProcesses(uid: UInt32)
    /// The user's crontab, and what it owns in the folders every user can write.
    case removeLeftovers(name: String, uid: UInt32)
    case deleteUser(name: String)
    case deleteGroup(name: String)
    case removeFile(path: String)
    /// A directory and what is in it, never through a link and never across volumes.
    case removeTree(path: String)
    case removeEmptyDirectory(path: String)
    /// The running `kinhin`, copied to `path`, owned by root and executable by everyone.
    case copyExecutable(path: String)
    /// `/etc/passwd` written whole (root, 0644), of which only the lines that change are shown.
    case passwd(path: String, contents: String, added: [String], removed: [String])

    /// The programs a step runs, each with its arguments. Empty for steps done with file calls.
    var commands: [[String]] {
        let dscl = ["/usr/bin/dscl", ".", "-create"]
        switch self {
        case .createGroup(let name, let gid):
            let record = "/Groups/\(name)"
            return [
                dscl + [record], dscl + [record, "PrimaryGroupID", String(gid)],
                dscl + [record, "RealName", "kinhin sandbox"], dscl + [record, "Password", "*"],
            ]
        case .createUser(let name, let uid, let gid, let home):
            let record = "/Users/\(name)"
            let attributes = [
                ("UniqueID", String(uid)), ("PrimaryGroupID", String(gid)),
                ("UserShell", "/usr/bin/false"), ("RealName", "kinhin sandbox user (\(name))"), ("IsHidden", "1"),
                // No password matches `*`, and without an AuthenticationAuthority there is none to set.
                ("Password", "*"),
                // Last: a record with a home has everything else, so installing again leaves it alone.
                ("NFSHomeDirectory", home),
            ]
            return [dscl + [record]] + attributes.map { dscl + [record, $0.0, $0.1] }
        case .killProcesses(let uid): return [["/usr/bin/pkill", "-9", "-U", String(uid)]]
        case .deleteUser(let name): return [["/usr/bin/dscl", ".", "-delete", "/Users/\(name)"]]
        case .deleteGroup(let name): return [["/usr/bin/dscl", ".", "-delete", "/Groups/\(name)"]]
        case .removeLeftovers(let name, let uid):
            return [
                ["/usr/bin/crontab", "-u", name, "-r"],
                [
                    "/usr/bin/find", "-P", "/private/tmp", "/private/var/tmp", "/Users/Shared", "-mindepth", "1",
                    "-user", String(uid), "-delete",
                ],
            ]
        case .removeTree(let path):
            // `-P`: never through a link. `-x`: never onto another volume.
            return [["/usr/bin/chflags", "-R", "-P", "nouchg,nouappnd", path], ["/bin/rm", "-rf", "-x", path]]
        case .directory, .claim, .file, .sudoers, .removeFile, .removeEmptyDirectory, .copyExecutable, .passwd:
            return []
        }
    }

    /// What `--dry-run` prints.
    public var description: String {
        let octal = { (mode: UInt16) in "0" + String(mode, radix: 8) }
        switch self {
        case .directory(let path, let owner, let group, let mode):
            return "mkdir \(path) (owner \(owner):\(group), mode \(octal(mode)))"
        case .claim(let path):
            return "create \(path) (owner 0:0, mode 0600), only if nothing is there"
        case .file(let path, let contents, let owner, let group, let mode):
            return "write \(path) (owner \(owner):\(group), mode \(octal(mode))):\n\(Self.indented(contents))"
        case .sudoers(let path, let contents):
            return "write \(path) (owner 0:0, mode 0440), after `visudo -cf` accepts it, and `visudo -c` the whole "
                + "configuration afterwards:\n\(Self.indented(contents))"
        case .removeFile(let path): return "remove \(path)"
        case .copyExecutable(let path): return "copy this kinhin to \(path) (owner 0:0, mode 0755)"
        case .passwd(let path, _, let added, let removed):
            let changes = removed.map { "    - \($0)" } + added.map { "    + \($0)" }
            return "change these lines of \(path), keeping every other:\n\(changes.joined(separator: "\n"))"
        case .removeEmptyDirectory(let path): return "rmdir \(path) (only if empty)"
        case .createGroup, .createUser, .killProcesses, .removeLeftovers, .deleteUser, .deleteGroup, .removeTree:
            return commands.map { $0.joined(separator: " ") }.joined(separator: "\n")
        }
    }

    private static func indented(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.isEmpty }
            .map { "    \($0)" }.joined(separator: "\n")
    }
}
