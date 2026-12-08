import Foundation

extension ImagePreparer {
    /// The source a bake clones from, with the digest it resolved to.
    struct ResolvedSource: Sendable {
        /// The options to bake with: `source` is digest-pinned when a digest was resolved.
        var options: Options
        /// The configured reference without any digest, or nil when the bake has nothing to record
        /// (a local VM, or a registry that could not be asked).
        var reference: String?
        var digest: String?
    }

    /// Pins a registry source to the digest the registry serves right now, so the image that is baked is exactly
    /// the image that gets recorded, even if the tag is republished while the bake runs.
    ///
    /// Only when `bakedImages` is set: that is how a caller says it wants the digest recorded, and it keeps a bake
    /// that records nothing from making a registry request. A registry that cannot be asked is not an error. The
    /// bake proceeds from the tag, as it always has, and records nothing.
    ///
    /// A source that is already pinned is not resolved again, but its tag is dropped before it reaches Tart
    /// (`repo:tag@sha256:…` → `repo@sha256:…`), with or without a store: the config keeps the tagged form
    /// (`kinhin image digest` and the app's pin write it), and Tart rejects it.
    func resolveSource(_ options: Options) async throws -> ResolvedSource {
        guard options.source.contains("/") else { return ResolvedSource(options: options) }
        let source = options.source
        if let digest = TartBaseImage.digestSuffix(source) {
            var pinned = options
            pinned.source = TartBaseImage.untagged(source)
            guard bakedImages != nil else { return ResolvedSource(options: pinned) }
            return ResolvedSource(options: pinned, reference: TartBaseImage.pinnedDigestSuffix(source), digest: digest)
        }
        guard bakedImages != nil else { return ResolvedSource(options: options) }
        do {
            let resolver = digestResolver ?? TartBaseImage.digestResolver ?? RegistryDigestResolver()
            let digest = try await resolver.resolveDigest(source)
            var pinned = options
            // Digest-only: Tart rejects `repo:tag@sha256:…`, so the tag is dropped and the digest pins it.
            pinned.source = "\(TartBaseImage.untagged(source))@\(digest)"
            Log.info("image", "baking \(options.target) from \(source) at \(digest)")
            return ResolvedSource(options: pinned, reference: source, digest: digest)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Log.warn(
                "image",
                "could not resolve a digest for \(source) (\(error.localizedDescription)); baking from the tag and "
                    + "recording nothing")
            return ResolvedSource(options: options)
        }
    }

    /// Remembers what a finished bake was made from. Called only after the commit succeeded.
    /// The toolchains are recorded even when no digest was resolved (a local source VM).
    func recordBake(
        _ resolved: ResolvedSource, target: String, source: String, toolchains: KinhinConfig.ToolchainsConfig?
    ) {
        guard let store = bakedImages else { return }
        if let reference = resolved.reference, let digest = resolved.digest {
            store.recordBake(image: target, source: reference, digest: digest)
        }
        store.recordToolchains(image: target, source: resolved.reference ?? source, toolchains: toolchains?.entries)
    }
}
