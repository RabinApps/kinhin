import Foundation

/// What Atlassian's scripts ask of `tart` and `sshpass`, and nothing else. Read strictly: an unknown command, option or
/// value is refused, so a new version of the runner fails instead of doing something nobody looked at.
///
/// The image, the size and the waiting times it names are checked for their form and then dropped: kinhin's own count.
enum OutsideRunnerRequest: Equatable, Sendable {
    /// Begins a step: the script deletes what it lists.
    case list
    case pull
    case clone(name: String)
    case set(name: String)
    case run(name: String, shares: [Share])
    case ip(name: String)
    case stop(name: String)
    case delete(names: [String])
    case ssh(ip: String, command: String)

    struct Share: Equatable, Sendable {
        let name: String
        /// As the runner wrote it; `OutsideRunnerShares` decides about it.
        let path: String
    }

    struct Refused: LocalizedError, Equatable {
        let what: String
        var errorDescription: String? { "kinhin refuses this: \(what)" }
    }

    static let shareNames: Set<String> = ["tmp", "build", "artifact", "cache", "ssh"]

    /// The most a request may hold, arguments and all.
    static let maximumBytes = 256 * 1024

    static func parse(tool: String, arguments: [String]) throws -> OutsideRunnerRequest {
        guard arguments.reduce(0, { $0 + $1.utf8.count }) <= maximumBytes,
            !arguments.contains(where: { $0.utf8.contains(0) })
        else { throw Refused(what: "a request this long or with a NUL") }
        switch tool {
        case "tart": return try tart(arguments)
        case "sshpass": return try sshpass(arguments)
        default: throw Refused(what: "the tool '\(tool.prefix(40))'")
        }
    }

    private static func tart(_ arguments: [String]) throws -> OutsideRunnerRequest {
        let rest = Array(arguments.dropFirst())
        switch (arguments.first, rest.count) {
        case ("list", _):
            guard rest == ["--source", "local", "-q"] else { break }
            return .list
        case ("pull", 1):
            try checkImage(rest[0])
            return .pull
        case ("clone", 2):
            try checkImage(rest[0])
            return .clone(name: try name(rest[1]))
        case ("set", 5):
            guard rest[1] == "--cpu", isNumber(rest[2]), rest[3] == "--memory", isNumber(rest[4]) else { break }
            return .set(name: try name(rest[0]))
        case ("run", 3...):
            guard rest[1] == "--no-audio", rest[2] == "--no-graphics" else { break }
            let shares = try rest.dropFirst(3).map(share)
            guard Set(shares.map(\.name)).count == shares.count else { break }
            return .run(name: try name(rest[0]), shares: shares)
        case ("ip", 3):
            guard rest[1] == "--wait", isNumber(rest[2]) else { break }
            return .ip(name: try name(rest[0]))
        case ("stop", 1): return .stop(name: try name(rest[0]))
        case ("delete", 1...): return .delete(names: try rest.map(name))
        default: break
        }
        throw Refused(what: "tart \(arguments.joined(separator: " ").prefix(200))")
    }

    private static func sshpass(_ arguments: [String]) throws -> OutsideRunnerRequest {
        guard arguments.count == 5, Array(arguments.prefix(3)) == ["-p", "admin", "ssh"],
            arguments[3].hasPrefix("admin@")
        else { throw Refused(what: "this use of sshpass") }
        let ip = String(arguments[3].dropFirst("admin@".count))
        guard TartController.isValidIPv4(ip) else { throw Refused(what: "ssh to this address") }
        return .ssh(ip: ip, command: arguments[4])
    }

    /// `--dir=<path or name in the guest>:<path on this Mac>`.
    private static func share(_ argument: String) throws -> Share {
        guard argument.hasPrefix("--dir=") else { throw Refused(what: "tart run \(argument.prefix(80))") }
        let parts = argument.dropFirst("--dir=".count).split(separator: ":", omittingEmptySubsequences: false)
        // A third part would be Tart's own options (`ro`, `tag=`).
        guard parts.count == 2, let name = parts[0].split(separator: "/").last.map(String.init),
            shareNames.contains(name)
        else { throw Refused(what: "the shared folder '\(argument.prefix(200))'") }
        return Share(name: name, path: String(parts[1]))
    }

    /// Only ever compared and printed back: the VM has the instance's own name.
    private static func name(_ value: String) throws -> String {
        guard value.range(of: #"^[A-Za-z0-9{][A-Za-z0-9._{}-]{0,254}\z"#, options: .regularExpression) != nil else {
            throw Refused(what: "the VM name '\(value.prefix(80))'")
        }
        return value
    }

    private static func checkImage(_ value: String) throws {
        guard value.range(of: #"^[A-Za-z0-9][A-Za-z0-9._:/@-]{0,254}\z"#, options: .regularExpression) != nil else {
            throw Refused(what: "the image name '\(value.prefix(80))'")
        }
    }

    private static func isNumber(_ value: String) -> Bool {
        value.range(of: #"^[0-9]{1,9}\z"#, options: .regularExpression) != nil
    }
}
