import Foundation

/// One prepared image whose source kinhin may check for a newer version.
public struct ImageUpdateCandidate: Sendable, Equatable {
    /// The local image name (`image:` or an `images:` entry's name).
    public let image: String
    /// The registry reference it is baked from, without a digest.
    public let reference: String
    public let mode: ImageUpdateMode

    public init(image: String, reference: String, mode: ImageUpdateMode) {
        self.image = image
        self.reference = reference
        self.mode = mode
    }
}

/// What a check found for one image.
public enum ImageUpdateStatus: Sendable, Equatable {
    /// The registry serves the digest that was baked.
    case upToDate(digest: String)
    /// Nothing was recorded for this image (it was baked before digests were recorded), so the registry's current
    /// digest was taken as the baseline. Nothing to update, and nothing is claimed about the image on disk.
    case baselineRecorded(digest: String)
    /// The registry serves a different digest than the one baked.
    case updateAvailable(baked: String, latest: String)
    /// The registry could not be asked; the next check tries again.
    case checkFailed(String)
}

/// Asks the registry whether a prepared image has a newer version than the one that was baked. It reads and
/// writes nothing but the baseline for an image that has none, and changes no image.
public struct ImageUpdateChecker: Sendable {
    let resolver: any DigestResolving
    let store: BakedImageStore

    public init(store: BakedImageStore, resolver: (any DigestResolving)? = nil) {
        self.store = store
        self.resolver = resolver ?? TartBaseImage.digestResolver ?? RegistryDigestResolver()
    }

    /// The Tart images a config would have checked: the primary `image:` and each `images:` entry whose mode is not
    /// `off` (unless `includingOff`, for a check the user asked for by name) and whose source is a registry reference that is not pinned to a digest. A pin means "stay here", and
    /// a local VM has no registry.
    public static func candidates(config cfg: KinhinConfig, includingOff: Bool = false) -> [ImageUpdateCandidate] {
        var result: [ImageUpdateCandidate] = []
        func consider(image: String, source: String, mode: ImageUpdateMode) {
            guard includingOff || mode != .off, source.contains("/"), !TartBaseImage.isDigestPinned(source) else {
                return
            }
            guard !result.contains(where: { $0.image == image }) else { return }
            result.append(ImageUpdateCandidate(image: image, reference: source, mode: mode))
        }
        let primary = ImagePreparer.Options(config: cfg)
        consider(image: primary.target, source: primary.source, mode: cfg.imageUpdates.mode)
        for entry in cfg.images {
            let options = ImagePreparer.Options(config: cfg, image: entry)
            consider(
                image: entry.name, source: options.source,
                mode: cfg.imageUpdates.effectiveMode(override: entry.update))
        }
        return result
    }

    public func check(_ candidate: ImageUpdateCandidate) async throws -> ImageUpdateStatus {
        store.reload()
        let latest: String
        do {
            latest = try await resolver.resolveDigest(candidate.reference)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return .checkFailed(error.localizedDescription)
        }
        guard let record = store.record(for: candidate.image), record.source == candidate.reference,
            let baked = record.current
        else {
            store.recordBake(image: candidate.image, source: candidate.reference, digest: latest)
            return .baselineRecorded(digest: latest)
        }
        return baked == latest ? .upToDate(digest: latest) : .updateAvailable(baked: baked, latest: latest)
    }
}
