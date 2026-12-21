import Foundation

/// A macOS user made for one `isolation: strict` task run and removed after it (`EphemeralUserProvisioner` asks root
/// to make and remove it). Its temp, cache and SwiftPM state are its own, so one run cannot read or write another's.
///
/// Its name is `_kinhinrun` and 8 hex digits, its uid is in `idRange`, and its home is `runs/<name>` under the sandbox
/// root. Every value is checked by `isValid` before root acts on it, so a name read from a caller is never used as
/// anything else.
public struct EphemeralUser: Sendable, Equatable {
    public static let namePrefix = "_kinhinrun"
    /// Below the pooled sandbox users' ids (`SandboxUserLayout.idRange`), which are 450...499.
    public static let idRange: ClosedRange<UInt32> = 400...449
    /// Tries to pick a free uid and name this many times before giving up.
    static let attempts = 16

    public var name: String
    public var uid: UInt32
    public var gid: UInt32
    public var home: String

    public init(name: String, uid: UInt32, gid: UInt32, home: String) {
        self.name = name
        self.uid = uid
        self.gid = gid
        self.home = home
    }

    /// The same user as `SandboxUserAccount`, which the sandbox scripts take. Its index and lock file are unused here.
    var account: SandboxUserAccount {
        SandboxUserAccount(index: 0, name: name, uid: uid, gid: gid, home: home, lockFile: "")
    }

    /// Whether `name` is one this program makes: the prefix, then exactly 8 lowercase hex digits.
    public static func isValidName(_ name: String) -> Bool {
        name.range(of: #"^_kinhinrun[0-9a-f]{8}$"#, options: .regularExpression) != nil
    }

    /// The name for the 8 hex digits `hex`, which must be exactly 8 lowercase hex digits.
    static func name(hex: String) -> String? {
        let name = namePrefix + hex
        return isValidName(name) ? name : nil
    }

    /// Whether this user's name, uid, group and home are the ones `layout` and the manifest allow.
    func isValid(in layout: SandboxUserLayout, group: UInt32) -> Bool {
        Self.isValidName(name) && Self.idRange.contains(uid) && gid == group && home == Self.home(name, in: layout)
    }

    static func home(_ name: String, in layout: SandboxUserLayout) -> String {
        "\(layout.runs)/\(name)"
    }

    /// Parses the one line `create` prints: `name uid gid home`. Throws when any value is not one `create` could make.
    static func parse(_ line: String, layout: SandboxUserLayout) throws -> EphemeralUser {
        let fields = line.split(separator: " ").map(String.init)
        guard fields.count == 4, let uid = UInt32(fields[1]), let gid = UInt32(fields[2]) else {
            throw SandboxError.separateUser("the ephemeral user was not reported in a form kinhin understands")
        }
        let user = EphemeralUser(name: fields[0], uid: uid, gid: gid, home: fields[3])
        guard user.isValid(in: layout, group: gid) else {
            throw SandboxError.separateUser("the ephemeral user \(fields[0]) is not one kinhin makes")
        }
        return user
    }
}
