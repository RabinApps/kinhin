import Foundation

/// Rebuilds a runtime's configured base image from config.yaml alone: the
/// macOS runner VM (base image, provision script) or a Linux image
/// rebuilt on top of the already-baked one when it exists. The app's
/// Prepare/Rebuild buttons and the setup checklist all go through here, so
/// no entry point drops a configured key. (`kinhin image prepare` adds its
/// own flag overrides on top of the same preparers.)
public enum ImageBuildService {
    /// `image` names which tart image to rebuild: nil or `image:` is the primary
    /// one, otherwise an `images:` entry. Ignored for the Linux runtimes.
    public static func rebuild(
        _ runtime: RuntimeID, config cfg: KinhinConfig, image: String? = nil, shell: ShellRunning = Shell()
    ) async throws {
        switch runtime {
        case .tart:
            let options = try tartOptions(config: cfg, image: image)
            let tart = try TartController(configuredPath: cfg.tartPath)
            var preparer = ImagePreparer(tart: tart, ssh: SSHExecutor())
            preparer.bakedImages = BakedImageStore()  // the baseline an image update check compares against
            try await preparer.run(options)
            // Derived project images were cloned from the base just replaced.
            await ProjectImageService.invalidate(base: options.target, tart: tart)
        case .appleContainer:
            guard let container = cfg.container else { throw ImageError.notConfigured(section: "container") }
            try await AppleContainerRuntime.startSystem(shell: shell)
            // Every pool's image, each once (one image without `container.pools:`).
            for target in container.poolImages {
                let base = LinuxImageOptions.baseImage(
                    configured: target, localImages: await AppleContainerRuntime(shell: shell).localImageNames(),
                    fallback: LinuxBaseImage.resolve(configured: container.baseImage(forImage: target)))
                var options = containerOptions(
                    container, target: target, base: base, stepTimeout: cfg.imageBakeTimeout)
                options.bakedImages = BakedImageStore()
                try await ContainerImagePreparer(shell: shell).prepare(options)
            }
        case .docker:
            guard let docker = cfg.docker else { throw ImageError.notConfigured(section: "docker") }
            let base = LinuxImageOptions.baseImage(
                configured: docker.image,
                localImages: await DockerRuntime(shell: shell, image: docker.image).localImageNames(
                    reusing: docker.image, for: docker.platform),
                fallback: LinuxBaseImage.resolve(configured: docker.baseImage))
            var options = dockerOptions(docker, base: base, stepTimeout: cfg.imageBakeTimeout)
            options.bakedImages = BakedImageStore()
            try await DockerImagePreparer(shell: shell).prepare(options)
        case .host:
            break  // host runners use the Mac itself: nothing to build
        }
    }

    /// Rebuilds the image the update checker calls `key` from its source as the registry serves it now, and records
    /// that digest. A macOS image goes through `rebuild`, which already bakes from the registry digest. A Linux
    /// image is baked on the registry base at the digest just resolved: a plain `rebuild` starts from the previous
    /// bake to stay incremental, which would never pick up a newer base.
    public static func update(
        _ key: String, config cfg: KinhinConfig, shell: ShellRunning = Shell(), resolver: (any DigestResolving)? = nil,
        store: BakedImageStore? = nil
    ) async throws {
        let (runtime, name) = ImageUpdateKey.parse(key)
        let store = store ?? BakedImageStore()
        func pin(_ source: String) async throws -> String {
            let digest = try await (resolver ?? TartBaseImage.digestResolver ?? RegistryDigestResolver())
                .resolveDigest(source)
            return digest
        }
        switch runtime {
        case .appleContainer:
            guard let container = cfg.container, container.poolImages.contains(name) else {
                throw ImageError.unknownImage(name)
            }
            let source = LinuxBaseImage.resolve(configured: container.baseImage(forImage: name))
            let digest = try await pin(source)
            try await AppleContainerRuntime.startSystem(shell: shell)
            var options = containerOptions(
                container, target: name, base: "\(source)@\(digest)", stepTimeout: cfg.imageBakeTimeout)
            options.bakedImages = store
            try await ContainerImagePreparer(shell: shell).prepare(options)
            store.recordBake(image: key, source: source, digest: digest)
        case .docker:
            guard let docker = cfg.docker, docker.image == name else { throw ImageError.unknownImage(name) }
            let source = LinuxBaseImage.resolve(configured: docker.baseImage)
            let digest = try await pin(source)
            var options = dockerOptions(
                docker, base: "\(source)@\(digest)", stepTimeout: cfg.imageBakeTimeout)
            options.bakedImages = store
            try await DockerImagePreparer(shell: shell).prepare(options)
            store.recordBake(image: key, source: source, digest: digest)
        case .tart, .host:
            try await rebuild(.tart, config: cfg, image: name, shell: shell)
        }
    }

    /// The bake options for one Apple container pool image. The provision script is the pool's own
    /// `provision_script`, else the section's `container.provision_script`; the top-level (macOS VM) one never applies
    /// to a Linux bake.
    static func containerOptions(
        _ container: KinhinConfig.ContainerConfig, target: String, base: String, stepTimeout: TimeInterval?
    ) -> LinuxImageOptions {
        LinuxImageOptions(
            image: base, target: target, toolchains: container.toolchains(forImage: target),
            platform: container.platform(forImage: target),
            docker: container.bakesDocker(image: target),
            provisionScriptPath: container.provisionScript(forImage: target), stepTimeout: stepTimeout)
    }

    /// The bake options for the Docker image (its own `docker.provision_script`, as for containers).
    static func dockerOptions(
        _ docker: KinhinConfig.DockerForgeConfig, base: String, stepTimeout: TimeInterval?
    ) -> LinuxImageOptions {
        LinuxImageOptions(
            image: base, target: docker.image, toolchains: docker.toolchains, platform: docker.platform,
            provisionScriptPath: docker.provisionScript, stepTimeout: stepTimeout)
    }

    /// The prepare options for a named tart image (nil/`image:` = the primary).
    public static func tartOptions(config cfg: KinhinConfig, image: String?) throws -> ImagePreparer.Options {
        guard let image, image != cfg.image else { return ImagePreparer.Options(config: cfg) }
        guard let entry = cfg.images.first(where: { $0.name == image }) else { throw ImageError.unknownImage(image) }
        return ImagePreparer.Options(config: cfg, image: entry)
    }
}
