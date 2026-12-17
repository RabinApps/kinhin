import Foundation

/// The paths of this host that a sandbox policy refers to, all absolute. Injectable so policies are tested without
/// the real home directory.
public struct SandboxHost: Sendable, Equatable {
    /// The real user's home, never the task's.
    public var home: String
    /// `getconf DARWIN_USER_TEMP_DIR`: per macOS user, so shared by every task and the user.
    public var darwinTemp: String
    /// `getconf DARWIN_USER_CACHE_DIR`, shared in the same way.
    public var darwinCache: String
    /// kinhin's support directory (config, state, logs).
    public var supportDirectory: String
    /// The run has no connection to `launchd` (`SandboxDetach`): a sandbox user's.
    public var detached: Bool
    /// Which folders are denied: a Mac's (Seatbelt) or a Linux host's (bubblewrap). Taken from the host it describes.
    public var isMacOS: Bool

    public init(
        home: String, darwinTemp: String, darwinCache: String, supportDirectory: String, detached: Bool = false,
        host: HostFacts = .current()
    ) {
        self.home = home
        self.darwinTemp = darwinTemp
        self.darwinCache = darwinCache
        self.supportDirectory = supportDirectory
        self.detached = detached
        self.isMacOS = host.os == .macOS
    }

    /// This host. `confstr` answers what `getconf` prints. Linux has no per-user Darwin directories, so both are
    /// empty there, and the policy leaves them out rather than open the shared `/tmp`.
    public static func current(host: HostFacts = .current()) -> SandboxHost {
        #if canImport(Darwin)
            let temp = darwinDirectory(_CS_DARWIN_USER_TEMP_DIR)
            let cache = darwinDirectory(_CS_DARWIN_USER_CACHE_DIR)
        #else
            let temp = ""
            let cache = ""
        #endif
        return SandboxHost(
            home: NSHomeDirectory(), darwinTemp: temp, darwinCache: cache, supportDirectory: Paths.appSupport.path,
            host: host)
    }

    #if canImport(Darwin)
        private static func darwinDirectory(_ name: Int32) -> String {
            var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
            guard confstr(name, &buffer, buffer.count) > 0 else { return NSTemporaryDirectory() }
            let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        }
    #endif
}
