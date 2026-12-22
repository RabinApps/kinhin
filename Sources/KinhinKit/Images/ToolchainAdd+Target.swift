import Foundation

extension ToolchainAdd {
    // MARK: - Target

    /// The image the tools go into, and which instances run it.
    public struct Target: Sendable, Equatable {
        enum Kind: Equatable, Sendable {
            /// The top-level `image:`.
            case defaultImage
            /// An `images:` entry.
            case image(String)
            case containerSection
            /// `container.pools:` entries sharing one image: they must declare the same toolchains.
            case containerPools([String])
            case docker
        }

        let kind: Kind
        let platform: ToolchainPlatform
        /// The guest user can write the system directories without sudo (Linux containers run as root).
        var runsAsRoot: Bool { kind == .docker || isContainer }
        var isContainer: Bool {
            switch kind {
            case .containerSection, .containerPools: return true
            case .defaultImage, .image, .docker: return false
            }
        }
        /// What the target is called in messages.
        public let title: String
        /// The command that bakes its image.
        public let prepareCommand: String
        /// The prepared image's name.
        let imageName: String
        /// The key its bake record is stored under.
        var recordKey: String {
            switch kind {
            case .defaultImage, .image: return imageName
            case .containerSection, .containerPools: return ImageUpdateKey.container(imageName)
            case .docker: return ImageUpdateKey.docker(imageName)
            }
        }
        /// The `toolchains:` it bakes today.
        let existing: KinhinConfig.ToolchainsConfig
    }

    static func target(named pool: String?, in config: KinhinConfig) throws -> Target {
        let images = config.images.map(\.name)
        let pools = config.container?.pools.map(\.name) ?? []
        func defaultImage() -> Target {
            Target(
                kind: .defaultImage,
                platform: config.baseImage.map(TartBaseImage.isLinux) == true ? .linux : .macOS,
                title: "image \(config.image)", prepareCommand: "kinhin image prepare", imageName: config.image,
                existing: config.toolchains ?? .init())
        }
        var names = (config.tartEnabled ? [config.image] + images : []) + pools
        if config.container != nil, pools.isEmpty { names.append("container") }
        if config.docker != nil { names.append("docker") }
        let choices = "the config has: \(names.joined(separator: ", "))"

        guard let pool else {
            guard config.tartEnabled else {
                throw ToolchainAddError.usage("Tart is not enabled: name a pool with --pool (\(choices))")
            }
            return defaultImage()
        }
        var matches: [Target] = []
        if config.tartEnabled, pool == config.image { matches.append(defaultImage()) }
        if config.tartEnabled, let image = config.images.first(where: { $0.name == pool }) {
            matches.append(
                Target(
                    kind: .image(pool), platform: image.toolPlatform, title: "image \(pool)",
                    prepareCommand: "kinhin image prepare --image \(pool)", imageName: pool,
                    existing: image.toolchains ?? .init()))
        }
        if let container = config.container {
            if let named = container.pools.first(where: { $0.name == pool }) {
                let image = ImageInventory.ociRunnableReference(named.image)
                let shared = container.pools.filter { ImageInventory.ociRunnableReference($0.image) == image }
                matches.append(
                    Target(
                        kind: .containerPools(shared.map(\.name)), platform: .linux,
                        title: "container pool\(shared.count > 1 ? "s" : "") "
                            + shared.map(\.name).joined(separator: ", "),
                        prepareCommand: "kinhin image prepare --container --pool \(pool)", imageName: named.image,
                        existing: named.toolchains ?? .init()))
            } else if pool == "container", container.pools.isEmpty {
                matches.append(
                    Target(
                        kind: .containerSection, platform: .linux, title: "the container image",
                        prepareCommand: "kinhin image prepare --container", imageName: container.image,
                        existing: container.toolchains ?? .init()))
            }
        }
        if let docker = config.docker, pool == "docker" {
            matches.append(
                Target(
                    kind: .docker, platform: .linux, title: "the Docker image",
                    prepareCommand: "kinhin image prepare --docker", imageName: docker.image,
                    existing: docker.toolchains ?? .init()))
        }
        guard let match = matches.first else { throw ToolchainAddError.usage("no pool '\(pool)': \(choices)") }
        guard matches.count == 1 else {
            throw ToolchainAddError.usage("'\(pool)' names both \(matches.map(\.title).joined(separator: " and "))")
        }
        return match
    }
}
