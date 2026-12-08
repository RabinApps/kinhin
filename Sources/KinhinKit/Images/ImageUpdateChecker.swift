import Foundation

/// One prepared image whose source kinhin may check for a newer version.
public struct ImageUpdateCandidate: Sendable, Equatable {
    /// The image's key: a macOS image's own name (`image:` or an `images:` entry), or `container:<name>` /
    /// `docker:<name>` for a Linux image, so a name used by two runtimes stays two images.
    public let image: String
    /// The registry reference it is baked from, without a digest.
    public let reference: String
    public let mode: ImageUpdateMode

    /// The image's own name, which the key is made from.
    public var name: String { ImageUpdateKey.parse(image).name }
    public var runtime: RuntimeID { ImageUpdateKey.parse(image).runtime }

    public init(image: String, reference: String, mode: ImageUpdateMode) {
        self.image = image
        self.reference = reference
        self.mode = mode
    }
}

extension Router.Snapshot {
    /// Whether work can land on Tart: it is the default pool, a route names it, or named images or a warm pool need it.
    /// (Explicit routing always lists a tart pool; that alone does not make a Docker fleet need tart.)
    func usesTart(warmPool: Int) -> Bool {
        model.defaultRuntime == .tart || model.routes.contains { $0.runtime == .tart } || !images.isEmpty
            || warmPool > 0
    }
}

extension KinhinConfig {
    /// Whether this config runs Tart VMs, by the rule the engine uses. A Docker-only or Apple-container-only fleet
    /// does not, so it has no macOS image worth asking a registry about.
    public func usesTart(host: HostResources) -> Bool {
        Router.Snapshot.make(config: self, host: host).usesTart(warmPool: warmPool)
    }
}

/// The key an image is tracked by: which runtime it is for and its own name.
public enum ImageUpdateKey {
    public static func container(_ name: String) -> String { "container:\(name)" }
    public static func docker(_ name: String) -> String { "docker:\(name)" }

    public static func parse(_ key: String) -> (runtime: RuntimeID, name: String) {
        if key.hasPrefix("container:") { return (.appleContainer, String(key.dropFirst("container:".count))) }
        if key.hasPrefix("docker:") { return (.docker, String(key.dropFirst("docker:".count))) }
        return (.tart, key)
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
    /// The registry has no public image by this name (a locally built image, or a private one), so there is nothing to
    /// follow. Not a failure: no baseline is recorded and the image is never rebuilt by an update.
    case notTracked(String)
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
    public static func candidates(
        config cfg: KinhinConfig, includingOff: Bool = false, tartInUse: Bool = true
    ) -> [ImageUpdateCandidate] {
        var result: [ImageUpdateCandidate] = []
        func consider(image: String, source: String, mode: ImageUpdateMode, linux: Bool = false) {
            // A macOS source is a registry reference or a local VM name; a Linux one is a Docker Hub name like
            // `ubuntu:24.04` as often as a registry path.
            guard includingOff || mode != .off, linux || source.contains("/"),
                !TartBaseImage.isDigestPinned(source)
            else { return }
            guard !result.contains(where: { $0.image == image }) else { return }
            result.append(ImageUpdateCandidate(image: image, reference: source, mode: mode))
        }
        let primary = ImagePreparer.Options(config: cfg)
        if tartInUse { consider(image: primary.target, source: primary.source, mode: cfg.imageUpdates.mode) }
        for entry in cfg.images where tartInUse {
            let options = ImagePreparer.Options(config: cfg, image: entry)
            consider(
                image: entry.name, source: options.source,
                mode: cfg.imageUpdates.effectiveMode(override: entry.update))
        }
        // The Linux images follow `image_updates.mode`: they have no per-image `update:`. A rebuild starts from
        // the base as the registry serves it (see `ImageBuildService.update`), so a reference with no registry
        // answer, or one pinned to a digest, is skipped like a macOS one.
        if let container = cfg.container {
            for target in container.poolImages {
                consider(
                    image: ImageUpdateKey.container(target),
                    source: LinuxBaseImage.resolve(configured: container.baseImage(forImage: target)),
                    mode: cfg.imageUpdates.mode, linux: true)
            }
        }
        if let docker = cfg.docker {
            consider(
                image: ImageUpdateKey.docker(docker.image),
                source: LinuxBaseImage.resolve(configured: docker.baseImage), mode: cfg.imageUpdates.mode,
                linux: true)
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
        } catch let error as ImageError {
            if case .notOnRegistry = error { return .notTracked(error.localizedDescription) }
            return .checkFailed(error.localizedDescription)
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
