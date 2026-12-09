import Foundation

/// The settings file `srt` reads. Its schema is strict: `deniedDomains` must be present even when empty, and any
/// validation error stops `srt` before it runs anything.
public struct SrtSettings: Codable, Sendable, Equatable {
    public struct Network: Codable, Sendable, Equatable {
        public var allowedDomains: [String]
        public var deniedDomains: [String]
    }

    public struct Filesystem: Codable, Sendable, Equatable {
        public var denyRead: [String]
        public var allowRead: [String]
        public var allowWrite: [String]
        public var denyWrite: [String]
        public var allowGitConfig: Bool
    }

    public var network: Network
    public var filesystem: Filesystem

    /// Throws `SandboxError.relativePath` for a path that is not absolute.
    public init(policy: SandboxPolicy) throws {
        let paths = policy.unreadable + policy.readable + policy.writable + policy.unwritable
        if let relative = paths.first(where: { !$0.hasPrefix("/") }) { throw SandboxError.relativePath(relative) }
        network = Network(allowedDomains: policy.allowedDomains, deniedDomains: [])
        filesystem = Filesystem(
            denyRead: policy.unreadable, allowRead: policy.readable, allowWrite: policy.writable,
            denyWrite: policy.unwritable, allowGitConfig: policy.allowsGitConfig)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
