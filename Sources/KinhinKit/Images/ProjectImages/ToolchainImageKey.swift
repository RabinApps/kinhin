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
/// too. It scopes the cache directory, and the bake reads that directory, so
/// a shared image would carry one repository's cache into another's jobs.
enum ToolchainImageKey {
    /// `p` + 8 hex characters, e.g. `p3a9f12c4`; 16 with a `cacheRepository` (the job's `owner/name`, set when its
    /// project shares the cache), where a repo file could otherwise be ground until it hits another repository's key.
    static func make(
        toolchains: KinhinConfig.ToolchainsConfig, base: String, platform: ToolchainPlatform,
        cacheRepository: String? = nil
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
        if let cacheRepository { parts.append("repository=\(normalized(repository: cacheRepository))") }
        let canonical = parts.joined(separator: "\n")
        let digest = SHA256.hash(data: Data(canonical.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "p" + hex.prefix(cacheRepository == nil ? 8 : 16)
    }

    /// The derived image name for a base image and key.
    static func imageName(base: String, key: String) -> String { "\(base)-\(key)" }

    /// Forges treat `Acme/API` and `acme/api` as one repository.
    static func normalized(repository: String) -> String {
        repository.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Sorted, trimmed, lower-cased so `Node@22` and `node@22` hash alike.
    private static func normalized(_ entries: [String]?) -> [String] {
        (entries ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.sorted()
    }
}
