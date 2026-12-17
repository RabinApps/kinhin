import Foundation

/// Which parts of the host a sandboxed run reads. The folders that hold people's files and other processes' scratch
/// space are denied; everything else (the system, `/opt`, `/usr/local`, `/Applications`) stays readable.
enum SandboxReadRules {
    /// Home folders, other volumes, and the shared and per-user temporary directories.
    static let denied = ["/Users", "/Volumes", "/private/tmp", "/private/var/tmp", "/private/var/folders"]

    /// The same for a Linux host, and `/run`, which holds other programs' sockets and login sessions' files. The run
    /// gets a `/dev` and `/proc` of its own.
    static let deniedOnLinux = ["/home", "/root", "/media", "/mnt", "/srv", "/tmp", "/var/tmp", "/run"]

    /// Keys that stay closed inside a folder `allow_read:` opens.
    static func secrets(home: String, isMacOS: Bool) -> [String] {
        isMacOS ? ["\(home)/.ssh", "\(home)/Library/Keychains"] : ["\(home)/.ssh", "\(home)/.gnupg"]
    }

    /// The folders a program and what it was installed with live in, to read back inside a denied one. Never a home
    /// folder or anything above it.
    static func toolRoots(of executables: [String], home: String) -> [String] {
        var roots: [String] = []
        for executable in executables {
            for path in [executable, resolved(executable)] {
                let folder = URL(fileURLWithPath: path).deletingLastPathComponent()
                // Homebrew links libraries from all over its prefix.
                if let cellar = path.range(of: "/Cellar/") {
                    roots.append(String(path[..<cellar.lowerBound]))
                } else if folder.lastPathComponent == "bin" {
                    let prefix = folder.deletingLastPathComponent()
                    roots.append(folder.path)
                    roots += ["lib", "libexec", "include"].map { prefix.appendingPathComponent($0).path }
                } else {
                    roots.append(folder.path)
                }
            }
        }
        var seen = Set<String>()
        return roots.filter { !covers($0, home) && seen.insert($0).inserted }
    }

    /// `~` and `~/…` are the real user's home, not the task's.
    static func expanded(_ path: String, home: String) -> String {
        path == "~" || path.hasPrefix("~/") ? home + path.dropFirst() : path
    }

    /// Why `path` (absolute) may not be an `allow_read:` entry, or nil. It may not uncover a home folder or anything
    /// above one, nor touch keys, the Keychain or kinhin's own files.
    static func refusal(
        of path: String, home: String, supportDirectory: String, isMacOS: Bool = HostPlatform.hasMacRuntimes
    ) -> String? {
        let homes = isMacOS ? "/Users" : "/home"
        for candidate in [path, resolved(path)] {
            if covers(candidate, home) || covers(candidate, homes) {
                return "it would open a whole home folder or more; name a folder inside it"
            }
            let parts = candidate.split(separator: "/")
            if parts.count == 2, "/\(parts[0])" == homes { return "it is another user's home folder" }
            for secret in secrets(home: home, isMacOS: isMacOS) + [supportDirectory] {
                if covers(secret, candidate) || covers(candidate, secret) {
                    return "it holds or contains keys or kinhin's own files"
                }
            }
        }
        return nil
    }

    /// Whether `inner` is `outer` or below it, without case: the Mac's volume usually ignores it.
    private static func covers(_ outer: String, _ inner: String) -> Bool {
        let outer = outer.lowercased()
        let inner = inner.lowercased()
        return inner == outer || inner.hasPrefix(outer.hasSuffix("/") ? outer : outer + "/")
    }

    private static func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }
}
