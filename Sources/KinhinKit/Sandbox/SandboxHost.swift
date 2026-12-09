import Foundation

/// The paths of this Mac that a sandbox policy refers to, all absolute. Injectable so policies are tested without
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

    public init(home: String, darwinTemp: String, darwinCache: String, supportDirectory: String) {
        self.home = home
        self.darwinTemp = darwinTemp
        self.darwinCache = darwinCache
        self.supportDirectory = supportDirectory
    }

    /// This Mac. `confstr` answers what `getconf` prints.
    public static func current() -> SandboxHost {
        SandboxHost(
            home: NSHomeDirectory(), darwinTemp: darwinDirectory(_CS_DARWIN_USER_TEMP_DIR),
            darwinCache: darwinDirectory(_CS_DARWIN_USER_CACHE_DIR), supportDirectory: Paths.appSupport.path)
    }

    private static func darwinDirectory(_ name: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(name, &buffer, buffer.count) > 0 else { return NSTemporaryDirectory() }
        let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
