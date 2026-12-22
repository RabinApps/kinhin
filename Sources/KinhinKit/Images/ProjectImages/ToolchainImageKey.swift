import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

/// Identity of a derived per-project image: a stable hash of the resolved
/// toolchain set, the platform, the cache-share setting and the base image
/// it is cloned from. Repos that resolve to the same set share one image,
/// unless they share the download cache: then the key names the repository
/// and its server too. It scopes the cache directory, and the bake reads that directory, so
/// a shared image would carry one repository's cache into another's jobs.
enum ToolchainImageKey {
    /// `p` + 16 hex characters, e.g. `p3a9f12c45b7d0e68`: long enough that a repo file cannot be ground until it hits
    /// another repository's key. `cacheRepository` is the job's repository when its project shares the cache.
    static func make(
        toolchains: KinhinConfig.ToolchainsConfig, base: String, platform: ToolchainPlatform,
        cacheRepository: CacheRepository? = nil
    ) -> String {
        var parts = [
            "base=\(base)",
            "platform=\(platform)",
            "cache=\(cacheRepository != nil)",
            "specs=\(normalized(toolchains.specs).joined(separator: ","))",
            "brew=\(normalized(toolchains.brew).joined(separator: ","))",
            "stacks=\(normalized(toolchains.stacks).joined(separator: ","))",
        ]
        // Appended only when set, so a set without release settings keeps the key (and image) it had.
        for (id, settings) in (toolchains.releases ?? [:]).sorted(by: { $0.key < $1.key }) {
            parts.append(
                "release=\(id),\(settings.checksum ?? ""),\(settings.repository ?? ""),\(settings.baseURL ?? "")")
        }
        if let cacheRepository {
            parts.append("server=\(cacheRepository.server)")
            parts.append("repository=\(cacheRepository.name)")
        }
        let canonical = parts.joined(separator: "\n")
        let digest = SHA256.hash(data: Data(canonical.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "p" + hex.prefix(16)
    }

    /// The derived image name for a base image and key.
    static func imageName(base: String, key: String) -> String { "\(base)-\(key)" }

    /// Whether `key` is one that kinhin made before keys had 16 characters. Nothing asks for such an image any more.
    static func isOutdated(_ key: String) -> Bool { key.wholeMatch(of: /p[0-9a-f]{8}/) != nil }

    /// Sorted, trimmed, lower-cased so `Node@22` and `node@22` hash alike.
    private static func normalized(_ entries: [String]?) -> [String] {
        (entries ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.sorted()
    }
}
