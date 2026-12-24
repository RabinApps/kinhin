import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// Names, ids and places of the sandbox users: a small pool of hidden macOS accounts that `kinhin sandbox install`
/// creates for `isolation: strict` tasks with `runtime: sandboxed`. Every name and path derives from a number checked
/// here, so nothing read from a file is used as a name or a path.
public struct SandboxUserLayout: Sendable, Equatable {
    public static let groupName = "_kinhinsb"
    static let namePrefix = "_kinhinsb"
    /// Above the ids macOS gives its own services, below 500 (which the login window hides).
    static let idRange: ClosedRange<UInt32> = 450...499
    public static let poolSizeRange = 1...8
    public static let defaultPoolSize = 2

    /// Holds the manifest, the slot locks and each user's home.
    var root: String
    var sudoersFile: String
    /// Where `getpwuid` looks when it cannot ask Open Directory, as in a run without `launchd`.
    var passwdFile: String
    /// Who must own the manifest and the directories above it: root, except in tests.
    var trustedOwner: uid_t

    public static let standard = SandboxUserLayout(
        root: "/private/var/kinhin-sandbox", sudoersFile: "/private/etc/sudoers.d/kinhin-sandbox",
        passwdFile: "/private/etc/passwd", trustedOwner: 0)

    var manifest: String { "\(root)/manifest.json" }
    var locks: String { "\(root)/locks" }
    /// The homes of the ephemeral users (`EphemeralUser`), one folder each, made and removed by root.
    var runs: String { "\(root)/runs" }
    var binaries: String { "\(root)/bin" }
    /// A root-owned copy of the `kinhin` that installed, which a run uses to give up `launchd` (`SandboxDetach`).
    var helper: String { "\(binaries)/kinhin" }

    static func name(_ index: Int) -> String { "\(namePrefix)\(index)" }
    func home(_ index: Int) -> String { "\(root)/\(Self.name(index))" }
    func lock(_ index: Int) -> String { "\(locks)/\(Self.name(index)).lock" }

    /// Whether `name` can be written into a sudoers rule as one user and nothing else: no blanks or punctuation that
    /// sudoers reads, not `ALL`, and not spelled like an alias (all capitals).
    static func isValidOwner(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z_][A-Za-z0-9_.-]{0,30}$"#, options: .regularExpression) == name
            .startIndex..<name.endIndex
            && name.range(of: #"^[A-Z][A-Z0-9_]*$"#, options: .regularExpression) == nil
            && name != "root" && !name.hasPrefix(namePrefix)
    }
}

/// One sandbox user of an installed pool.
public struct SandboxUserAccount: Sendable, Equatable {
    public var index: Int
    public var name: String
    public var uid: UInt32
    public var gid: UInt32
    public var home: String
    /// Held, by the installing user, while a run uses this account.
    public var lockFile: String
}

/// What `kinhin sandbox install` created, kept in a root-owned file: the only proof that an account is kinhin's.
struct SandboxUserManifest: Codable, Sendable, Equatable {
    struct User: Codable, Sendable, Equatable {
        var index: Int
        var uid: UInt32
    }

    var version = 1
    /// The installing user, the only one the sudoers rule lets run as the pool.
    var owner: String
    var ownerUID: UInt32
    var gid: UInt32
    var users: [User]

    /// Throws when any value is not one `install` could have written.
    func validate() throws {
        guard version == 1, SandboxUserLayout.isValidOwner(owner), ownerUID >= 500,
            SandboxUserLayout.idRange.contains(gid), !users.isEmpty,
            users.allSatisfy({
                SandboxUserLayout.poolSizeRange.contains($0.index) && SandboxUserLayout.idRange.contains($0.uid)
            }),
            Set(users.map(\.index)).count == users.count, Set(users.map(\.uid)).count == users.count
        else {
            throw SandboxError.separateUser("the sandbox user manifest holds values kinhin does not write")
        }
    }

    func accounts(in layout: SandboxUserLayout) -> [SandboxUserAccount] {
        users.sorted { $0.index < $1.index }.map {
            SandboxUserAccount(
                index: $0.index, name: SandboxUserLayout.name($0.index), uid: $0.uid, gid: gid,
                home: layout.home($0.index), lockFile: layout.lock($0.index))
        }
    }

    /// The manifest on this Mac, nil when nothing is installed. It is trusted only as a plain file that nobody but
    /// root could have written, inside a directory of the same kind.
    static func load(_ layout: SandboxUserLayout, system: any SandboxUserSystem) throws -> SandboxUserManifest? {
        guard let file = system.item(at: layout.manifest) else { return nil }
        guard let directory = system.item(at: layout.root), directory.kind == .directory,
            directory.owner == layout.trustedOwner, directory.mode & 0o022 == 0, file.kind == .file,
            file.owner == layout.trustedOwner, file.mode & 0o022 == 0
        else {
            throw SandboxError.separateUser(
                "\(layout.manifest) is not a file only root can change, so it is not trusted")
        }
        let manifest: SandboxUserManifest
        do {
            manifest = try JSONDecoder().decode(Self.self, from: system.read(layout.manifest))
        } catch {
            throw SandboxError.separateUser("\(layout.manifest) cannot be read: \(error.localizedDescription)")
        }
        try manifest.validate()
        return manifest
    }
}
