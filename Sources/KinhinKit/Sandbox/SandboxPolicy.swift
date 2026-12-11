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

/// What one sandboxed command may touch. Reads are allowed unless denied; writes and network are denied unless
/// allowed. Every path is absolute.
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

    public init(
        profile: SandboxProfile, unreadable: [String], readable: [String], writable: [String], unwritable: [String],
        allowsGitConfig: Bool, allowedDomains: [String], environmentAllowList: [String]
    ) {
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

    /// The policy of `profile` for the run in `directory`. `allowedDomains` adds to the profile's own;
    /// `isolatedFrom` are directories holding other runs, unreadable except for this run's own.
    public static func make(
        _ profile: SandboxProfile, directory: SandboxTaskDirectory, host: SandboxHost,
        allowedDomains: [String] = [], isolatedFrom: [String] = []
    ) -> SandboxPolicy {
        var writable = [directory.work.path, directory.home.path, directory.temporary.path]
        var domains: [String] = []
        switch profile {
        case .generic:
            break
        case .node:
            domains = ["registry.npmjs.org"]
            writable.append(host.darwinTemp)
        case .xcode:
            writable += [
                directory.derivedData.path, host.darwinTemp, host.darwinCache,
                "\(host.home)/Library/Caches/org.swift.swiftpm", "\(host.home)/Library/org.swift.swiftpm",
            ]
        }
        for domain in allowedDomains where !domains.contains(domain) { domains.append(domain) }
        let secrets = ["\(host.home)/.ssh", "\(host.home)/Library/Keychains", "/private/tmp/claude"]
        return SandboxPolicy(
            profile: profile, unreadable: secrets + [host.supportDirectory] + isolatedFrom,
            readable: [directory.root.path], writable: writable.filter { !$0.isEmpty }, unwritable: sharedScratch,
            allowsGitConfig: true, allowedDomains: domains, environmentAllowList: defaultEnvironmentAllowList)
    }
}
