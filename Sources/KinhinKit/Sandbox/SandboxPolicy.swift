import Foundation

/// A named set of permissions, sized for a kind of work.
public enum SandboxProfile: String, Codable, Sendable, CaseIterable {
    /// Shell and scripts: no network, writes only inside the run's directory.
    case generic
    /// `generic` plus the npm registry.
    case node
    /// macOS builds with SwiftPM and `xcodebuild`. No network, so no remote package dependencies.
    case xcode
}

/// What one sandboxed command may touch. Reads are allowed outside the folders denied here; writes and network are
/// denied unless allowed. Every path is absolute.
public struct SandboxPolicy: Sendable, Equatable {
    public var profile: SandboxProfile
    /// Paths that may not be read.
    public var unreadable: [String]
    /// Paths inside an `unreadable` one that may be read after all.
    public var readable: [String]
    public var writable: [String]
    /// Paths that may not be written even if something else allows them.
    public var unwritable: [String]
    /// `srt`'s `filesystem.allowGitConfig`: lifts its built-in write denial of `.git/config`, without which
    /// `git clone` and `git init` fail. It opens no new directory (writes still need `writable`), and `srt` anchors
    /// that denial at its own working directory, so with `srt` started in the run's `work/` only repositories there
    /// are affected. Git hooks stay denied.
    public var allowsGitConfig: Bool
    /// Domains the command may reach; empty = no network.
    public var allowedDomains: [String]
    /// Names of variables taken over from the caller's environment; every other one is dropped.
    public var environmentAllowList: [String]
    /// The proxy decrypts HTTPS and refuses a request that names another host than the one it is sent to.
    public var inspectsTLS: Bool

    public init(
        profile: SandboxProfile, unreadable: [String], readable: [String], writable: [String], unwritable: [String],
        allowsGitConfig: Bool, allowedDomains: [String], environmentAllowList: [String], inspectsTLS: Bool = false
    ) {
        self.inspectsTLS = inspectsTLS
        self.profile = profile
        self.unreadable = unreadable
        self.readable = readable
        self.writable = writable
        self.unwritable = unwritable
        self.allowsGitConfig = allowsGitConfig
        self.allowedDomains = allowedDomains
        self.environmentAllowList = environmentAllowList
    }

    public static let defaultEnvironmentAllowList = ["LANG", "LC_ALL", "LC_CTYPE", "TERM"]

    /// `srt` makes this writable for every command, so runs could talk through it unless it is denied.
    static let sharedScratch = ["/tmp/claude", "/private/tmp/claude"]

    /// What no run on this host may read, whoever started it.
    static func unreadable(on host: SandboxHost) -> [String] {
        let secrets = SandboxReadRules.secrets(home: host.home, isMacOS: host.isMacOS)
        guard host.isMacOS else {
            // By name too: a Linux account's home can be anywhere.
            return SandboxReadRules.deniedOnLinux + [host.home] + secrets
        }
        return SandboxReadRules.denied + secrets + ["/private/tmp/claude"]
    }

    /// Without `launchd`, `confstr` names no directory of the user's, and Swift's linker step, which the build service
    /// starts without `TMPDIR`, makes its temporary directory in `/private/tmp`. The second entry is what is inside.
    static let detachedLinkerScratch = [
        "/private/tmp/TemporaryDirectory.*", "/private/tmp/TemporaryDirectory.*/**/*",
    ]

    /// The policy of `profile` for the run in `directory`. `allowedDomains` adds to the profile's own;
    /// `isolatedFrom` are directories holding other runs, unreadable except for this run's own. `tools` are the
    /// programs the run needs to read and `allowRead` the task's `allow_read:` entries; an entry that would uncover
    /// keys or a home folder is left out.
    public static func make(
        _ profile: SandboxProfile, directory: SandboxTaskDirectory, host: SandboxHost,
        allowedDomains: [String] = [], isolatedFrom: [String] = [], tools: [String] = [], allowRead: [String] = [],
        inspectTLS: Bool = false
    ) -> SandboxPolicy {
        var writable = [directory.work.path, directory.home.path, directory.temporary.path]
        var domains: [String] = []
        var darwin: [String] = []
        var unwritable = host.isMacOS ? sharedScratch : ["/tmp/claude"]
        switch profile {
        case .generic:
            break
        case .node:
            domains = ["registry.npmjs.org"]
        case .xcode:
            // The build service starts the linker without the run's variables, and `xcodebuild` writes results there
            // whatever `TMPDIR` says.
            darwin = [host.darwinTemp].filter { !$0.isEmpty }
            // Where `/usr/bin/git` and the other Xcode shims look up what to run, for the user too.
            // Both spellings: `srt` does not resolve the `/var` link for a path that does not exist yet.
            unwritable += darwin.flatMap { folder in
                let file = "\(folder)/xcrun_db"
                return file.hasPrefix("/var/") ? [file, "/private\(file)"] : [file]
            }
            writable += [directory.derivedData.path] + darwin
            if host.detached {
                writable += detachedLinkerScratch
                darwin += detachedLinkerScratch
            }
        }
        for domain in allowedDomains where !domains.contains(domain) { domains.append(domain) }
        let extra = allowRead.map { SandboxReadRules.expanded($0, home: host.home) }.filter {
            SandboxReadRules.refusal(
                of: $0, home: host.home, supportDirectory: host.supportDirectory, isMacOS: host.isMacOS) == nil
        }
        // `/usr/bin/git` and the other Xcode shims look their tools up here, and complain on every call without it.
        let toolCache = host.darwinTemp.isEmpty ? [] : ["\(host.darwinTemp)/xcrun_db"]
        // The secrets stay listed by name: `srt` denies a path nested in a re-allowed one only when it is named.
        return SandboxPolicy(
            profile: profile,
            unreadable: unreadable(on: host) + [host.supportDirectory] + isolatedFrom
                + [directory.outsideMarker.path],
            readable: (host.isMacOS ? [directory.root] : directory.readOnlyParts).map(\.path) + darwin + toolCache
                + SandboxReadRules.toolRoots(of: tools, home: host.home) + extra,
            writable: writable.filter { !$0.isEmpty }, unwritable: unwritable,
            allowsGitConfig: true, allowedDomains: domains, environmentAllowList: defaultEnvironmentAllowList,
            inspectsTLS: inspectTLS)
    }
}
