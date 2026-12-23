import Foundation

/// The Seatbelt profile Atlassian's runner and its shims run under.
///
/// The guest writes to folders the runner reads afterwards (artifacts, caches, test reports), so a guest can leave a link
/// to any file of this Mac there and have the runner upload it, or leave one for the runner to write through. Seatbelt
/// decides by the file a path ends at, whatever links, hard links, letter case or `/System/Volumes/Data` led to it, so
/// a short list of readable folders answers all of those at once. Everything not named here is denied: other files and
/// even their size, the Keychain, Apple events, `launchd` jobs, other processes and this Mac's own services.
///
/// TCP goes to one port only, the relay's, which decides where a connection may go. The rule cannot also say "on this
/// Mac": macOS 26 matches no `localhost` rule, so it names the port alone, and the runner can reach that port number on
/// any host. The kernel picks it at random from the dynamic range at each start, and the relay holds it on loopback.
struct OutsideRunnerSandbox: Sendable {
    let layout: OutsideRunnerLayout
    /// The runner package with its JDK, resolved.
    let program: URL
    let runnerFolder: String
    /// The loopback port of the runner's network relay (`OutsideRunnerTunnel`), its only way out over TCP.
    let relayPort: UInt16

    static let launcher = "/usr/bin/sandbox-exec"

    /// What Atlassian's scripts for this Mac call, and the shells. No interpreter that could make system calls, and
    /// nothing from a folder the runner can write to.
    static let commands = [
        "/bin/bash", "/bin/cat", "/bin/chmod", "/bin/echo", "/bin/ls", "/bin/mkdir", "/bin/rm", "/bin/sh", "/bin/sleep",
        "/usr/bin/env", "/usr/bin/false", "/usr/bin/grep", "/usr/bin/id", "/usr/bin/nohup", "/usr/bin/sw_vers",
        "/usr/bin/touch", "/usr/bin/true", "/usr/bin/uname", "/usr/bin/xargs", "/usr/sbin/sysctl",
    ]

    private static let systemFolders = [
        "/usr/lib", "/usr/share", "/usr/bin", "/usr/sbin", "/bin", "/sbin", "/System/Library", "/System/Cryptexes",
        "/System/Volumes/Preboot/Cryptexes", "/Library/Apple/System", "/private/var/db/timezone", "/private/var/select",
    ]

    private static let systemFiles = [
        "/dev/null", "/dev/random", "/dev/urandom", "/private/etc/localtime", "/private/etc/hosts",
        "/private/etc/resolv.conf", "/private/etc/services", "/private/etc/protocols",
    ]

    func profile() throws -> String {
        let read = [layout.work, layout.temporary, layout.home, layout.shims, program].map(\.path)
        let readFiles = [layout.logback, layout.secretArguments, layout.insideMarker].map(\.path)
        // `getcwd` and every path lookup in Java ask about the folders above. Without `/dev` it would not find
        // `/dev/random` and make its own, poor, random numbers.
        let above = Set(
            (read + readFiles + Self.systemFolders + Self.systemFiles + [layout.link.path]).flatMap(Self.parents)
        )
        .union(["/", "/var", "/tmp", "/etc", "/private", "/private/var", "/private/etc", layout.link.path])
        let runner = layout.work.appendingPathComponent(runnerFolder).path
        let shares = OutsideRunnerRequest.shareNames.sorted().map { "\(runner)/\($0)" }
        let java = OutsideRunnerProgram.javaHome(program: program, host: .macOS).path
        return """
            (version 1)
            (deny default)
            (allow process-fork)
            (allow process-exec
              \(try literals(Self.commands))
              \(try literals(["\(java)/bin/java", "\(java)/lib/jspawnhelper"]))
              \(try subpaths([layout.shims.path])))
            (allow process-info* (target same-sandbox))
            (allow signal (target same-sandbox))
            (allow sysctl-read)
            (allow file-read-metadata \(try literals(above.sorted())))
            (allow file-read* (literal "/")
              \(try subpaths(Self.systemFolders + read))
              \(try literals(Self.systemFiles + readFiles)))
            (allow file-map-executable
              \(try subpaths(["/usr/lib", "/usr/bin", "/usr/sbin", "/bin", "/System", program.path, layout.shims.path])))
            (allow file-write* \(try subpaths([layout.work.path, layout.temporary.path])) (literal "/dev/null"))
            ; The helper hands these folders to Tart: none of them may turn into a link after it has looked.
            (deny file-write* \(try literals([layout.work.path, runner])))
            (deny file-write-create (require-all (vnode-type SYMLINK) (require-any \(try literals(shares)))))
            (deny file-link)
            (deny file-write-setugid)
            (allow network-outbound (remote tcp "*:\(relayPort)"))
            (allow network-outbound \(try literals(["/private/var/run/mDNSResponder", layout.socket.path])))

            """
    }

    private static func parents(_ path: String) -> [String] {
        var result: [String] = []
        var url = URL(fileURLWithPath: path).deletingLastPathComponent()
        while url.path != "/" {
            result.append(url.path)
            url = url.deletingLastPathComponent()
        }
        return result
    }

    private func literals(_ paths: [String]) throws -> String {
        try paths.map { "(literal \(try Self.quoted($0)))" }.joined(separator: " ")
    }

    private func subpaths(_ paths: [String]) throws -> String {
        try paths.map { "(subpath \(try Self.quoted($0)))" }.joined(separator: " ")
    }

    static func quoted(_ path: String) throws -> String {
        guard path.hasPrefix("/"), !path.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else {
            throw OutsideRunnerRequest.Refused(what: "a folder whose path cannot be written into a sandbox profile")
        }
        return "\"" + path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            + "\""
    }
}
