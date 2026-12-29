import Foundation

/// Reads what one image of a config is made from, as a recipe another machine can build.
struct RecipeBuilder {
    let config: KinhinConfig
    /// What each prepared image was baked from.
    var record: (String) -> BakedImageRecord?
    /// Reads a setup script; nil for a path that isn't set.
    var readScript: (String?) throws -> (path: String, content: String)? = ImagePreparer.resolveProvisionScript

    /// The recipe, where its script is, and what the person saving it should know.
    struct Result {
        var recipe: Recipe
        var scriptPath: String?
        var notes: [String]
    }

    /// `guest` settles what a Tart base runs when its name doesn't say.
    func build(_ source: RecipeSource, guest: GuestOS? = nil) throws -> Result {
        var result: Result
        switch source {
        case .tartPrimary:
            guard config.tartEnabled else {
                throw RecipeError.notBuildable(
                    "the config has no Tart image. Name what to save with --container or --docker")
            }
            result = try tart(
                name: config.image, base: config.baseImage, labels: config.imageLabels, toolchains: config.toolchains,
                script: nil, guest: guest)
        case .tartImage(let name):
            result = try tartImage(name, guest: guest)
        case .container(let pool):
            result = try container(pool: pool)
        case .docker:
            result = try docker()
        }
        if result.recipe.base.digest == nil {
            let reference = result.recipe.base.reference
            // Only a Tart bake records the digest it used.
            result.notes.append(
                "the exact version of \(reference) isn't known, so another machine may get a newer one. "
                    + (result.recipe.runtime == .tart ? "Prepare the image first, or pin" : "Pin")
                    + " base_image to what `kinhin image digest \(reference)` prints")
        }
        return result
    }

    // MARK: - Tart

    private func tartImage(_ name: String, guest: GuestOS?) throws -> Result {
        if name == config.image, config.tartEnabled { return try build(.tartPrimary, guest: guest) }
        guard let image = config.images.first(where: { $0.name == name }) else {
            let names = (config.tartEnabled ? [config.image] : []) + config.images.map(\.name)
            throw RecipeError.notBuildable(
                "the config has no Tart image named '\(name)'"
                    + (names.isEmpty ? "" : ". It has: \(names.joined(separator: ", "))"))
        }
        return try tart(
            name: image.name, base: image.baseImage, labels: image.labels, toolchains: image.toolchains,
            script: image.provisionScript, guest: guest)
    }

    private func tart(
        name: String, base: String?, labels: [String]?, toolchains: KinhinConfig.ToolchainsConfig?, script: String?,
        guest: GuestOS?
    ) throws -> Result {
        var source = base ?? TartBaseImage.defaultReference
        if !source.contains("/") {
            // A bake expands the short names of the images kinhin knows; every other bare name is a VM on this Mac.
            let bare = TartBaseImage.pinnedDigestSuffix(source)
            guard let known = TartBaseImage.reference(forShortName: bare) else { throw Self.notPublished(bare) }
            source = known + source.dropFirst(bare.count)
        }
        let resolvedBase = try published(source, key: name)
        let os = try Self.guest(of: resolvedBase.reference, stated: guest)
        // The bake's own rule: an entry's script replaces the `tart:` one for its guest.
        let resolved = try readScript(script ?? config.tart.provisionScript(for: os))
        return Result(
            recipe: Recipe(
                runtime: .tart, guest: os == .macOS ? .macOS : .linux, base: resolvedBase, labels: labels ?? [],
                toolchains: Self.filled(toolchains), provisionScript: resolved?.content),
            scriptPath: resolved?.path, notes: [])
    }

    /// The system in a Tart base. Its name tells for the images kinhin knows and for anything called macOS; otherwise it
    /// decides which script applies, so it is asked for and never guessed.
    private static func guest(of reference: String, stated: GuestOS?) throws -> GuestOS {
        let known: GuestOS? =
            TartBaseImage.isLinux(reference)
            ? .linux : reference.lowercased().contains("macos") ? .macOS : nil
        guard let known else {
            guard let stated else {
                throw RecipeError.notBuildable(
                    "kinhin can't tell which system \(reference) runs. Say so with --guest macos or --guest linux")
            }
            return stated
        }
        if let stated, stated != known {
            throw RecipeError.notBuildable(
                "\(reference) runs \(known == .macOS ? "macOS" : "Linux"), which --guest contradicts")
        }
        return known
    }

    // MARK: - Containers

    private func container(pool name: String?) throws -> Result {
        guard let container = config.container else {
            throw RecipeError.notBuildable("the config has no container: section")
        }
        let names = container.pools.map(\.name)
        let image: String
        let labels: [String]?
        if let name {
            guard let pool = container.pools.first(where: { $0.name == name }) else {
                throw RecipeError.notBuildable(
                    names.isEmpty
                        ? "the config has no container pools, so leave --pool out"
                        : "the config has no container pool named '\(name)'. It has: \(names.joined(separator: ", "))")
            }
            image = pool.image
            labels = pool.labels
        } else {
            guard names.isEmpty else {
                throw RecipeError.notBuildable(
                    "the config has more than one container pool. Pick one with --pool: "
                        + names.joined(separator: ", "))
            }
            image = container.image
            labels = container.labels
        }
        let base = LinuxBaseImage.resolve(configured: container.baseImage(forImage: image))
        let script = try readScript(container.provisionScript(forImage: image))
        return Result(
            recipe: Recipe(
                runtime: .container, guest: .linux, base: try published(base, key: ImageUpdateKey.container(image)),
                platform: container.platform(forImage: image), labels: labels ?? [],
                toolchains: Self.filled(container.toolchains(forImage: image)),
                dockerInside: container.bakesDocker(image: image) ? true : nil, provisionScript: script?.content),
            scriptPath: script?.path,
            notes: Self.unknownContents(of: image, base: container.baseImage(forImage: image)))
    }

    private func docker() throws -> Result {
        guard let docker = config.docker else {
            throw RecipeError.notBuildable("the config has no docker: section")
        }
        let base = LinuxBaseImage.resolve(configured: docker.baseImage)
        let script = try readScript(docker.provisionScript)
        return Result(
            recipe: Recipe(
                runtime: .docker, guest: .linux,
                base: try published(base, key: ImageUpdateKey.docker(docker.image)), platform: docker.platform,
                toolchains: Self.filled(docker.toolchains), provisionScript: script?.content),
            scriptPath: script?.path, notes: Self.unknownContents(of: docker.image, base: docker.baseImage))
    }

    /// `image:` may also name an image that was built elsewhere, which kinhin runs as it is. The config looks the same
    /// as for one kinhin bakes on its default base, so a name that isn't one of kinhin's gets a warning.
    private static func unknownContents(of image: String, base: String?) -> [String] {
        let name = image.split(separator: "/").last ?? ""
        guard base == nil, !name.hasPrefix("kinhin-") else { return [] }
        return [
            "the recipe starts from kinhin's default base, because the config sets no base_image. If you built "
                + "\(image) yourself, what you put in it is not in the recipe"
        ]
    }

    // MARK: - The base

    /// `configured` as a base another machine can pull: the digest it is pinned to, else the one `key`'s image was baked
    /// from, as long as that bake used the same reference.
    private func published(_ configured: String, key: String) throws -> Recipe.Base {
        let reference = TartBaseImage.pinnedDigestSuffix(configured)
        guard !Self.isLocal(reference) else { throw Self.notPublished(reference) }
        if let pin = TartBaseImage.digestSuffix(configured) { return .init(reference: reference, digest: pin) }
        let baked = record(key).flatMap { $0.source == reference ? $0.current : nil }
        return .init(reference: reference, digest: baked)
    }

    /// Whether a reference can only be found on this machine: a registry on it, or an image kinhin built.
    private static func isLocal(_ reference: String) -> Bool {
        let parts = reference.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return InstanceNaming.isOurs(reference) }
        let host = parts[0].hasPrefix("[") ? "::1" : String(parts[0].prefix { $0 != ":" })
        return ForgeHTTP.isLoopback(host: host)
    }

    private static func notPublished(_ name: String) -> RecipeError {
        .notBuildable(
            "the base image '\(name)' exists only on this machine, so another one couldn't build from it. Set "
                + "base_image to a published image, such as \(TartBaseImage.defaultReference), or push yours to a "
                + "registry first")
    }

    /// nil for a set that installs nothing.
    private static func filled(_ toolchains: KinhinConfig.ToolchainsConfig?) -> KinhinConfig.ToolchainsConfig? {
        toolchains.flatMap { $0.entries.isEmpty ? nil : $0 }
    }
}
