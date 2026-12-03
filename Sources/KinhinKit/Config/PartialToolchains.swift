import Foundation

// MARK: - `toolchains:` as written

extension PartialConfig {
    /// Public because `ConfigLoader.parseToolchains` (the shared validation
    /// entry for project toolchains) exposes it.
    public struct PartialToolchains: Decodable {
        public var specs: [String]?
        public var brew: [String]?
        public var stacks: [String]?
        public var releases: [String: PartialRelease]?
        /// Removed key: decoded only so the loader can point at `toolchain_cache:`.
        var cache: PartialCachePolicy?

        public init(specs: [String]? = nil, brew: [String]? = nil, stacks: [String]? = nil) {
            self.specs = specs
            self.brew = brew
            self.stacks = stacks
        }

        enum CodingKeys: String, CodingKey, CaseIterable {
            case specs, brew, stacks, releases, cache
        }
    }

    /// One `toolchains.releases.<tool>` entry as written.
    public struct PartialRelease: Decodable {
        var checksum: String?
        var repository: String?
        var baseURL: String?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case checksum, repository
            case baseURL = "base_url"
        }
    }
}
