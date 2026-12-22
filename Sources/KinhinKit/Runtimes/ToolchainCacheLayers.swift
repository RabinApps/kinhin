import Foundation

// MARK: - Promotion hook

/// What a runner's private cache layer holds when its instance is torn down, and where it came from.
public struct CachePromotionRequest: Sendable, Equatable {
    public let instanceID: String
    /// The project image key scoping the cache, nil = the whole cache.
    public let scope: String?
    public let origin: JobOrigin
    /// The runner's private copy: everything its jobs wrote.
    public let layer: URL
    /// The shared cache it was cloned from.
    public let seed: URL

    public init(instanceID: String, scope: String?, origin: JobOrigin, layer: URL, seed: URL) {
        self.instanceID = instanceID
        self.scope = scope
        self.origin = origin
        self.layer = layer
        self.seed = seed
    }
}

/// The one way a runner's cache writes can reach the shared cache. Consulted when an instance is torn down; answering
/// `true` merges the layer into the seed without overwriting anything already there. A hook must vouch for the whole
/// layer (a trusted job, content checked): a layer written by a hostile job poisons every later job that reads the seed.
public protocol CachePromotionHook: Sendable {
    func shouldPromote(_ request: CachePromotionRequest) async -> Bool
}

/// The default: nothing a runner writes ever reaches the shared cache. Only `kinhin image prepare`, which runs trusted
/// installs and mounts the cache directly, fills the seed.
public struct NeverPromote: CachePromotionHook {
    public init() {}
    public func shouldPromote(_ request: CachePromotionRequest) async -> Bool { false }
}

// MARK: - Layers

/// Per-instance private copies of the shared toolchain cache. The shared cache is a read-only seed that guests never
/// see: each instance gets its own clone (an APFS `clonefile` through `cp -c`, so it costs no disk until a job writes)
/// and that clone is what is mounted into the guest, at the same guest path as before. A job can fill, corrupt or
/// poison its own layer; the seed, and every other instance's layer, stay as they were.
struct ToolchainCacheLayers: Sendable {
    let shell: ShellRunning
    let promotion: CachePromotionHook
    /// Directory holding one layer per instance; defaults to `toolchain-layers` beside the cache, so a clone never
    /// crosses volumes when `toolchain_cache_path:` points elsewhere.
    let root: @Sendable () -> URL
    /// The seed for a scope (`ToolchainCacheMount.hostDirectory`); injectable so tests stay out of Application Support.
    let seed: @Sendable (String?) -> URL

    static let directoryName = "toolchain-layers"

    init(
        shell: ShellRunning = Shell(), promotion: CachePromotionHook = NeverPromote(),
        root: @escaping @Sendable () -> URL = {
            Paths.toolchainCache.deletingLastPathComponent().appendingPathComponent(directoryName, isDirectory: true)
        },
        seed: @escaping @Sendable (String?) -> URL = { ToolchainCacheMount.hostDirectory(scope: $0) }
    ) {
        self.shell = shell
        self.promotion = promotion
        self.root = root
        self.seed = seed
    }

    func layerURL(id: String) -> URL { root().appendingPathComponent(Self.safeName(id), isDirectory: true) }
    private func metaURL(id: String) -> URL { root().appendingPathComponent(Self.safeName(id) + ".json") }

    /// Instance ids are VM or container names; keep anything else out of a path component.
    static func safeName(_ id: String) -> String {
        String(id.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "." ? $0 : "_" })
    }

    private struct Meta: Codable {
        let scope: String?
        let origin: String
    }

    /// The host directory to mount for `id`. A layer that exists (recovery of a booted instance) is reused as it is.
    func prepare(id: String, scope: String?, origin: JobOrigin) async throws -> URL {
        let layer = layerURL(id: id)
        if FileManager.default.fileExists(atPath: layer.path) { return layer }
        // `cp -R` copies a symlink as a link, which would make the "private" layer the shared cache itself.
        let source = seed(scope).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root(), withIntermediateDirectories: true)
        // A clone first (instant on APFS); a plain copy when the volume cannot clone.
        var result = try await shell.run(["/bin/cp", "-c", "-R", source.path, layer.path], cwd: nil, timeout: 600)
        if !result.succeeded {
            // A half-made copy is worthless; a leftover would be reused as a layer.
            try? FileManager.default.removeItem(at: layer)
            result = try await shell.run(["/bin/cp", "-R", source.path, layer.path], cwd: nil, timeout: 600)
        }
        guard result.succeeded else {
            // Same: never leave a partial layer behind.
            try? FileManager.default.removeItem(at: layer)
            throw ContainerManagerError.commandFailed(what: "cloning the toolchain cache", stderr: result.stderr)
        }
        let meta = Meta(scope: scope, origin: origin.rawValue)
        bestEffort("cache", "recording the layer's origin for \(id)") {
            try JSONEncoder().encode(meta).write(to: metaURL(id: id), options: .atomic)
        }
        return layer
    }

    /// Ends `id`'s layer: asks the promotion hook, merges the layer into the seed when it says yes (never overwriting
    /// an entry already there), then deletes the layer. Never throws: a teardown must not fail over a cache.
    func discard(id: String) async {
        let layer = layerURL(id: id)
        guard FileManager.default.fileExists(atPath: layer.path) else { return }
        // No readable metadata means an unknown origin (below), not an error.
        let meta = (try? Data(contentsOf: metaURL(id: id))).flatMap { try? JSONDecoder().decode(Meta.self, from: $0) }
        // A layer with no readable origin is treated as unknown: never promotable by a hook that checks origin.
        let origin = meta.flatMap { JobOrigin(rawValue: $0.origin) } ?? .unknown
        let request = CachePromotionRequest(
            instanceID: id, scope: meta?.scope, origin: origin, layer: layer, seed: seed(meta?.scope))
        if await promotion.shouldPromote(request) {
            do {
                let merged = try await shell.run(
                    ["/bin/cp", "-R", "-n", layer.path + "/.", request.seed.path], cwd: nil, timeout: 600)
                if !merged.succeeded {
                    Log.warn(
                        id, "promoting the cache layer failed: \(LogRedactor.head(merged.stderr, limit: 200))")
                }
            } catch {
                Log.warn(id, "promoting the cache layer failed: \(error.localizedDescription)")
            }
        }
        bestEffort("cache", "removing the cache layer of \(id)") {
            try FileManager.default.removeItem(at: layer)
            // The sidecar may never have been written (see `prepare`); nothing to clean then.
            try? FileManager.default.removeItem(at: metaURL(id: id))
        }
    }
}
