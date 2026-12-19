import Foundation

/// The settings file `srt` reads. Its schema is strict: `deniedDomains` must be present even when empty, and any
/// validation error stops `srt` before it runs anything.
public struct SrtSettings: Codable, Sendable, Equatable {
    public struct Network: Codable, Sendable, Equatable {
        public var allowedDomains: [String]
        public var deniedDomains: [String]
        /// Set together or not at all (`SandboxPolicy.inspectsTLS`): `srt` decrypts HTTPS with a certificate authority
        /// it makes for the run, answers 421 to a request whose Host header or TLS server name is not the host it is
        /// sent to, and refuses a tunnel it cannot see into. Left out of the file when unset; the schema is strict.
        public var tlsTerminate: TLSTerminate?
        public var requireHostMatch: Bool?
        public var refuseOpaqueTunnels: Bool?

        /// No options: the certificate authority is `srt`'s own, new for each run.
        public struct TLSTerminate: Codable, Sendable, Equatable {}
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
    /// Linux: the program `srt` starts as bubblewrap.
    public var bwrapPath: String?

    /// Throws `SandboxError.relativePath` for a path that is not absolute.
    public init(policy: SandboxPolicy, bwrapPath: String? = nil) throws {
        self.bwrapPath = bwrapPath
        let paths = policy.unreadable + policy.readable + policy.writable + policy.unwritable
        if let relative = paths.first(where: { !$0.hasPrefix("/") }) { throw SandboxError.relativePath(relative) }
        network = Network(
            allowedDomains: policy.allowedDomains, deniedDomains: [],
            tlsTerminate: policy.inspectsTLS ? Network.TLSTerminate() : nil,
            requireHostMatch: policy.inspectsTLS ? true : nil, refuseOpaqueTunnels: policy.inspectsTLS ? true : nil)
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
