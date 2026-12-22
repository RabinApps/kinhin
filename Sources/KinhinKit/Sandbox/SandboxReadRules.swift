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
    /// above one, nor touch keys, the Keychain or kinhin's own files, under whatever name it reaches them.
    static func refusal(
        of path: String, home: String, supportDirectory: String, isMacOS: Bool = HostPlatform.hasMacRuntimes
    ) -> String? {
        let homes = isMacOS ? "/Users" : "/home"
        let closed = secrets(home: home, isMacOS: isMacOS) + [supportDirectory]
        for candidate in spellings(of: path, protected: [homes, home] + closed) {
            if covers(candidate, home) || covers(candidate, homes) {
                return "it would open a whole home folder or more; name a folder inside it"
            }
            let parts = candidate.split(separator: "/")
            if parts.count == 2, folded("/\(parts[0])") == folded(homes) { return "it is another user's home folder" }
            for secret in closed where covers(secret, candidate) || covers(candidate, secret) {
                return "it holds or contains keys or kinhin's own files"
            }
        }
        return nil
    }

    /// Where macOS mounts the volume that holds `/Users`; a path below it is the same file as the one without it.
    private static let dataVolume = "/System/Volumes/Data"

    /// `path` as written and with its links resolved, and again with every folder of it that is the same file as one of
    /// `protected`, or as a folder above one, called by that name. The last finds names only the disk knows to be equal:
    /// a link, a file ID, another case or another Unicode spelling.
    private static func spellings(of path: String, protected: [String]) -> [String] {
        var known: [(id: FileID, path: String)] = []
        for path in protected {
            for (folder, _) in ancestors(of: path) where !known.contains(where: { $0.path == folder }) {
                if let id = FileID(folder) { known.append((id, folder)) }
            }
        }
        var found: [String] = []
        for written in [path, resolved(path)] {
            found.append(withoutDataVolume(written))
            for (folder, rest) in ancestors(of: written) {
                guard let id = FileID(folder) else { continue }
                found += known.filter { $0.id == id }.map { joined($0.path, rest) }
            }
        }
        return found
    }

    /// The file a path names, through links.
    private struct FileID: Equatable {
        var device: dev_t
        var inode: ino_t

        init?(_ path: String) {
            var info = stat()
            guard stat(path, &info) == 0 else { return nil }
            device = info.st_dev
            inode = info.st_ino
        }
    }

    /// `path` and every folder above it, each with the part of `path` below it.
    private static func ancestors(of path: String) -> [(folder: String, rest: [Substring])] {
        let parts = path.split(separator: "/")
        return (0...parts.count).map { ("/" + parts.prefix($0).joined(separator: "/"), Array(parts.dropFirst($0))) }
    }

    private static func joined(_ folder: String, _ rest: [Substring]) -> String {
        "/" + (folder.split(separator: "/") + rest).joined(separator: "/")
    }

    /// Also `/System/Volumes`, which holds the volume. `/System` itself stays allowed: it is readable anyway.
    private static func withoutDataVolume(_ path: String) -> String {
        let clean = joined(path, [])
        if folded(clean) == folded("/System/Volumes") { return "/" }
        guard covers(dataVolume, clean) else { return clean }
        return joined("/", Array(clean.split(separator: "/").dropFirst(dataVolume.split(separator: "/").count)))
    }

    /// Whether `inner` is `outer` or below it, as the Mac's volume compares names: without case or Unicode form.
    private static func covers(_ outer: String, _ inner: String) -> Bool {
        let outer = folded(outer)
        let inner = folded(inner)
        return inner == outer || inner.hasPrefix(outer.hasSuffix("/") ? outer : outer + "/")
    }

    /// Case folding, unlike lowercasing, makes one letter of `s` and the long `ſ`, or of `k` and the Kelvin sign.
    private static func folded(_ name: String) -> String {
        name.decomposedStringWithCanonicalMapping.folding(options: .caseInsensitive, locale: nil)
    }

    private static func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }
}
