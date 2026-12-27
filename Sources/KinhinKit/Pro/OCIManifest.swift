import Foundation

/// The parts of an OCI image index, manifest and config that kinhin reads.
struct OCIDescriptor: Codable, Sendable, Equatable {
    struct Platform: Codable, Sendable, Equatable {
        var architecture: String?
        var os: String?
        var variant: String?
    }
    var mediaType: String?
    let digest: String
    let size: Int64
    var platform: Platform?
    var annotations: [String: String]?
}

/// An index has `manifests`, a manifest has `config` and `layers`.
struct OCIManifest: Decodable, Sendable {
    static let mediaType = "application/vnd.oci.image.manifest.v1+json"
    private static let mediaTypes = [mediaType, "application/vnd.docker.distribution.manifest.v2+json"]
    /// The kinds of layers kinhin can search and every runtime can load.
    private static let layerTypes = [
        "application/vnd.oci.image.layer.v1.tar", "application/vnd.oci.image.layer.v1.tar+gzip",
        "application/vnd.docker.image.rootfs.diff.tar", "application/vnd.docker.image.rootfs.diff.tar.gzip",
    ]
    /// The most any of these documents may hold.
    static let maxBytes: Int64 = 4 << 20

    var mediaType: String?
    var manifests: [OCIDescriptor]?
    var config: OCIDescriptor?
    var layers: [OCIDescriptor]?

    static func read(_ data: Data) throws -> OCIManifest {
        do {
            return try JSONDecoder().decode(OCIManifest.self, from: data)
        } catch {
            throw RecipeImageError.unusableArchive("its manifest can't be read")
        }
    }

    /// The config and the layers, in the order they apply. Throws unless this is the manifest of one Linux image.
    func parts() throws -> (config: OCIDescriptor, layers: [OCIDescriptor]) {
        guard mediaType.map(Self.mediaTypes.contains) ?? true, let config, let layers, !layers.isEmpty else {
            throw RecipeImageError.unusableArchive("its manifest isn't one of a container image")
        }
        for part in [config] + layers {
            guard RecipeImageContent.isDigest(part.digest), part.size > 0 else {
                throw RecipeImageError.unusableArchive("its manifest names a part with a malformed digest")
            }
        }
        for layer in layers where !Self.layerTypes.contains(layer.mediaType ?? "") {
            let type = VisibleText.render(String((layer.mediaType ?? "none").prefix(100)))
            throw RecipeImageError.unreadableLayer(
                "a layer is stored in a form kinhin doesn't read (\(type)). Build the image again with gzip layers")
        }
        return (config, layers)
    }
}

/// An image's config: what it runs on, and the text that an upload would show to everybody in the workspace.
struct OCIImageConfig: Decodable, Sendable {
    struct Settings: Decodable, Sendable {
        var Env: [String]?
        var Cmd: [String]?
        var Entrypoint: [String]?
        var Labels: [String: String]?
    }
    struct Step: Decodable, Sendable {
        var created_by: String?
        var comment: String?
    }
    var architecture: String?
    var os: String?
    var config: Settings?
    var history: [Step]?

    static func read(_ data: Data, for platform: LinuxPlatform) throws -> OCIImageConfig {
        let config: OCIImageConfig
        do {
            config = try JSONDecoder().decode(OCIImageConfig.self, from: data)
        } catch {
            throw RecipeImageError.unusableArchive("its config can't be read")
        }
        let found = "\(config.os ?? "unknown")/\(config.architecture ?? "unknown")"
        guard found == platform.rawValue else {
            throw RecipeImageError.unusableArchive(
                "it is made for \(VisibleText.render(found)), and the recipe is for \(platform.rawValue)")
        }
        return config
    }
}
