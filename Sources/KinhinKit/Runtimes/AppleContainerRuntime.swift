import Foundation

/// Execution runtime backed by Apple's `container` CLI
/// (github.com/apple/container): every runner is a lightweight Linux
/// micro-VM on Apple silicon — stronger isolation than a shared Docker VM
/// (one microVM per container) with far less overhead than a full Tart
/// macOS VM. Registration runs inside the container via `container exec`
/// (no SSH, no guest IP); the engine's forge-side ephemeral watches
/// (GitHub deregistration, Gitea idle grace) apply unchanged because the
/// agents register with the forges under the same naming scheme.
public struct AppleContainerRuntime: Runtime {
    public let id: RuntimeID = .appleContainer

    /// The `container` binary runner (injectable for tests).
    let shell: ShellRunning
    /// Linux image baked with the runner agents (`kinhin image prepare`).
    let image: String
    /// vCPUs per runner container.
    let cpus: Int
    /// Memory per runner container (bytes).
    let memoryBytes: Int64
    /// Docker inside each runner container (`container.docker`).
    let docker: Bool
    /// Extra `container run` arguments (`container.flags`), already validated by the loader.
    let flags: [String]
    /// The architecture each runner container runs (`container.platform`); amd64 runs under Rosetta for Linux.
    let platform: LinuxPlatform
    /// The shared Docker Hub cache this pool's dockerd pulls through; nil = none (Docker off, `cache: false`, or a
    /// runtime built outside the engine). See `AppleContainerRuntime+DockerCache`.
    var registryCache: DockerRegistryCache?
    /// The persistent Docker volumes this pool's runners keep their Docker state in; nil = none (Docker off, or
    /// `build_cache` off). See `AppleContainerRuntime+BuildCache`.
    var buildCacheVolumes: DockerBuildCacheVolumes?
    /// The pool's name ("" for the section's unnamed pool), which names its build cache volumes.
    var poolName = ""
    /// `build_cache_gb` of the pool; nil = the default size.
    var buildCacheGB: Int?
    /// The volumes Kinhin Relay runs keep each repo's Docker cache in (`RelayDockerCacheVolumes`); one actor for
    /// every pool, so two runners never lease one volume.
    var relayVolumes: DockerBuildCacheVolumes?
    /// Binary-path override (tests); nil resolves from PATH/brew prefixes.
    let binPath: String?
    /// Existence probe for the binary (tests inject a constant; production
    /// checks the filesystem).
    let exists: @Sendable (String) -> Bool

    public init(
        shell: ShellRunning = Shell(),
        image: String = "kinhin-ci-linux",
        cpus: Int = 4,
        memoryGB: Int = 8,
        docker: Bool = false,
        flags: [String] = [],
        platform: LinuxPlatform = .native,
        binPath: String? = nil,
        exists: @escaping @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) {
        self.shell = shell
        self.image = image
        self.cpus = cpus
        self.memoryBytes = Int64(memoryGB) * 1_073_741_824
        self.docker = docker
        self.flags = flags
        self.platform = platform
        self.binPath = binPath
        self.exists = exists
    }

    /// Resolved path of the `container` CLI (the Homebrew cask installs to
    /// /usr/local/bin; PATH and common prefixes are honored). Public so the
    /// CLI doctor and app fix-actions invoke the same binary the runtime uses.
    public static var resolvedBinaryPath: String {
        Paths.findExecutable(named: "container") ?? "/usr/local/bin/container"
    }

    /// Resolved path of the `container` CLI.
    var bin: String { binPath ?? Self.resolvedBinaryPath }

    /// Private cache layers; nil = live ones (tests inject).
    var cacheLayers: ToolchainCacheLayers?
    /// The instances whose runner stays on this Mac, each step in a fresh container (`AppleContainerRuntime+OutsideRunner`).
    var outside: any OutsideRunning = LiveOutsideRunners()
    /// `reserve.disk_gb`, which such an instance's steps keep free on this Mac; nil = the default.
    var reserveDiskGB: Int?
    /// The pool's `disk_gb`: what a step of such an instance may write to its folders on this Mac; nil = the default.
    var diskGB: Int?
    /// `OutsideRunner.servesContainerSteps`; the engine's own (tests turn it on).
    var servesOutsideSteps = OutsideRunner.servesContainerSteps

    /// The shared container-CLI driver in Apple `container`'s dialect.
    var cli: LinuxContainerCLI {
        LinuxContainerCLI(
            shell: shell, bin: bin,
            dialect: .init(
                tag: "container", listVerb: "list", removeVerb: "delete",
                listNameArguments: ["--quiet"], imageListArguments: ["image", "list", "--quiet"],
                imageRemoveArguments: ["image", "delete"], runFlags: Self.platformRunFlags(platform),
                shapeNote: platform == .arm64 ? nil : platform.rawValue, sandboxFlags: ["--cap-add", "SYS_ADMIN"]),
            image: image, cpus: cpus, memoryBytes: memoryBytes,
            poolRunFlags: Self.poolRunFlags(docker: docker, flags: flags), startsDocker: docker,
            buildsThroughBuildxBuilder: platform == .amd64, keepsDockerState: docker && buildCacheVolumes != nil,
            strictRefusal: strictRefusal, networks: networks, firewall: firewall, cacheLayerStore: cacheLayers)
    }

    /// Why this pool starts no `strict` container; nil when it can.
    var strictRefusal: StrictRefusal? { StrictRefusal.containerPool(docker: docker, flags: flags) }

    /// The private networks `strict` containers run on.
    var networks: ContainerNetworks { ContainerNetworks(shell: shell, bin: bin) }

    /// The firewall of `strict` containers: an init image.
    var firewall: GuestFirewall {
        GuestFirewall(method: .initImage, shell: shell, bin: bin, addresses: hostAddresses)
    }

    /// This Mac's addresses, which a `strict` container must not reach (tests inject).
    var hostAddresses: @Sendable () -> [HostAddresses.Interface] = { HostAddresses.ipv4() }

    /// Removes the networks left by instances that no longer exist (`ContainerNetworks.sweep`).
    func sweepOrphanNetworks(grace: TimeInterval, now: Date = Date(), owns: (String) -> Bool) async throws {
        try await networks.sweep(grace: grace, now: now, owns: owns) { try await existingInstanceIDs() }
    }

    /// The runtime for one Apple container pool: its image, shape, Docker, flags and platform, the engine's shared
    /// Docker Hub cache when the pool uses it, and the engine's build cache volumes when the pool keeps Docker state.
    init(
        shell: ShellRunning, pool: KinhinConfig.ContainerConfig.Pool, registryCache: DockerRegistryCache? = nil,
        buildCacheVolumes: DockerBuildCacheVolumes? = nil,
        exists: @escaping @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) {
        self.init(
            shell: shell, image: pool.image, cpus: pool.cpus, memoryGB: pool.memoryGB, docker: pool.docker,
            flags: pool.flags, platform: pool.platform, exists: exists)
        self.registryCache = pool.usesDockerCache ? registryCache : nil
        self.buildCacheVolumes = pool.usesDockerBuildCache ? buildCacheVolumes : nil
        self.poolName = pool.name
        self.buildCacheGB = pool.dockerBuildCacheGB
        self.diskGB = pool.diskGB
    }

    /// The `container run` flags that pick the architecture: none on native arm64 (the argv is exactly as before
    /// platforms), `--platform linux/amd64` otherwise, which Apple container runs under Rosetta for Linux.
    static func platformRunFlags(_ platform: LinuxPlatform) -> [String] {
        platform == .arm64 ? [] : ["--platform", platform.rawValue]
    }

    /// The `container run` flags a pool adds after kinhin's own: every Linux capability when it runs Docker (dockerd
    /// needs them for its iptables chains and to remount `/proc/sys`), then the user's `flags:` as given.
    static func poolRunFlags(docker: Bool, flags: [String]) -> [String] {
        (docker ? ["--cap-add", "ALL"] : []) + flags
    }

    // MARK: - Health

    public func health() async -> RuntimeHealth {
        let resolved = binPath ?? Paths.findExecutable(named: "container")
        guard let resolved, exists(resolved) else {
            return .missing(
                tool: "apple container",
                fix: "brew install container && container system start --enable-kernel-install"
            )
        }
        // The CLI exists; require the host API service to be running
        // (every command fails opaquely without it).
        do {
            if try await run([resolved, "system", "status"]).succeeded { return .ready }
        } catch {
            Log.warn("container", "system status probe failed: \(error.localizedDescription)")
        }
        return .broken("the container system service is not running — start it with: container system start")
    }

    // MARK: - Lifecycle (the shared container CLI)

    public func provision(id: String, route: RepoRoute) async throws {
        if route.outsideRunner { return try await provisionOutside(id: id, route: route) }
        // A Relay run never shares the pool's build cache: other repos' jobs wrote it. A run that saves the cache
        // gets its own repo's volume; any other run starts with an empty Docker.
        if let relay = route.relay {
            guard docker, let sizeGB = relay.dockerCacheGB, let key = relay.repoKey, let relayVolumes else {
                return try await cli.provision(id: id, route: route)
            }
            let volume = await relayVolumes.lease(
                for: id, pool: RelayDockerCacheVolumes.pool(repoKey: key, sizeGB: sizeGB), sizeGB: sizeGB)
            do {
                try await cli.provision(
                    id: id, route: route, extraRunFlags: volume.map(DockerBuildCacheVolumes.runFlags(volume:)) ?? [])
            } catch {
                await relayVolumes.provisioned(id)
                throw error
            }
            await relayVolumes.provisioned(id)
            return
        }
        guard let buildCacheVolumes else { return try await cli.provision(id: id, route: route) }
        try await provisionWithBuildCache(id: id, route: route, volumes: buildCacheVolumes)
    }

    /// The bootstrap script (same forge scripts the Docker runtime uses —
    /// Linux agent paths), run inside the container via `container exec`.
    /// `name` is the container's id; a pool that uses the Docker Hub cache
    /// first points the container's dockerd at it (`dockerDaemonJSON`).
    public func registrationScript(
        forge: Forge, token: String, runnerTokens: [String: String], name: String,
        runnerCount: Int, route: RepoRoute, labels: [String]?
    ) async throws -> String {
        if route.outsideRunner {
            throw TartError.outsideRunnerUnavailable(vm: name, reason: "no script registers it")
        }
        let daemonJSON = try await dockerDaemonJSON(for: name)
        return try cli.registrationScript(
            forge: forge, token: token, runnerTokens: runnerTokens, name: name, runnerCount: runnerCount,
            route: route, labels: labels, dockerDaemonJSON: daemonJSON)
    }

    public func awaitReady(id: String, timeout: TimeInterval) async throws -> String? {
        if isOutsideInstance(id) { return nil }
        try await cli.awaitRunning(id, timeout: timeout)
        return nil  // exec transport: no address to dial
    }

    public func execRegistration(_ id: String, ip: String?, _ script: String, timeout: TimeInterval) async throws
        -> ShellResult
    {
        // Never a guest script on this Mac, nor in a container that belongs to the helper.
        if isOutsideInstance(id) {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: "no script can run in it")
        }
        return try await cli.exec(id, script, timeout: timeout)
    }

    public func streamExec(
        _ id: String, ip: String?, _ script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws {
        if isOutsideInstance(id) { throw StepLogStreamError.unsupported }
        try await cli.stream(id, script, timeout: timeout, onOutput: onOutput)
    }

    public func teardown(id: String) async throws {
        if isOutsideInstance(id) { return try await teardownOutside(id: id) }
        if buildCacheVolumes != nil { await stopDockerCleanly(id) }
        try await cli.teardown(id: id)
    }

    /// Ids of all known containers (running + stopped) — the recovery path
    /// enumerates instances through the runtime, no per-runtime branch.
    public func existingInstanceIDs() async throws -> [String] {
        let outsideIDs = try outsideInstanceIDs()
        let listed = try await cli.containerIDs(all: true)
        return listed + Set(outsideIDs).subtracting(listed).sorted()
    }

    public func state(id: String) async throws -> InstanceState {
        if isOutsideInstance(id) { return outsideState(id) }
        return try await cli.state(id: id)
    }

    /// Local list of image references (for the checklist's image-present
    /// row and the doctor).
    public func localImageNames() async -> [String] {
        await cli.localImageNames()
    }

    /// The local image names; throws when the CLI cannot list them (`localImageNames` reads that as none).
    public func listedImageNames() async throws -> [String] {
        try await cli.listImageNames()
    }

    /// Disk usage of every local image, in whole GB — the shared inventory's
    /// size column and per-runtime total. Empty when the CLI can't say: the
    /// rows then read "—", never a wrong number.
    public func localImageSizes() async -> [String: Int] {
        await cli.localImageSizes(arguments: ["image", "list", "--format", "json"], parse: Self.parseImageSizes)
    }

    /// The init image (vminit) the installed `container` release boots its VMs with; nil when it cannot be read.
    public func initImageReference() async -> String? {
        // A failed read only means the current init image is unknown, and the caller then keeps every firewall tag.
        guard let result = try? await run([bin, "system", "property", "list", "--format", "json"], timeout: 60),
            result.succeeded
        else { return nil }
        return GuestFirewallImages.vminitReference(in: result.stdout)
    }

    /// Image reference → ids of every container (any owner, any state) that runs from it. Throws when the CLI cannot
    /// list its containers.
    public func imageUsers() async throws -> [String: [String]] {
        try await cli.containerImageUsers(
            arguments: ["list", "--all", "--format", "json"], parse: Self.parseContainerImages)
    }

    /// `container list --format json` as `(id, image reference)` pairs. Pure so tests pin it.
    static func parseContainerImages(_ text: String) throws -> [(container: String, image: String)] {
        // Unreadable output is an error, not "no containers": the caller would then call every image unused.
        guard let data = text.data(using: .utf8),
            // Unreadable output falls to the throw below, never to "no containers".
            let containers = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else {
            throw ContainerManagerError.commandFailed(
                what: "container: listing containers", stderr: "could not read the output")
        }
        return containers.compactMap { container in
            guard let configuration = container["configuration"] as? [String: Any],
                let id = configuration["id"] as? String,
                let image = configuration["image"] as? [String: Any],
                let reference = image["reference"] as? String
            else { return nil }
            return (id, reference)
        }
    }

    /// `container image list --format json` as whole GB: each entry's
    /// `variants[].size` (bytes — the FULL SIZE column) summed is the local
    /// disk the image occupies. Keyed by every name form the `-q` listing
    /// may print (`alpine:3.20` vs the JSON's fully qualified
    /// `docker.io/library/alpine:3.20`). Pure so tests pin the parsing.
    static func parseImageSizes(_ text: String) -> [String: Int] {
        guard let data = text.data(using: .utf8),
            // Sizes are cosmetic: unreadable output shows "—", never a wrong number.
            let images = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [:] }
        var sizes: [String: Int] = [:]
        for image in images {
            guard let configuration = image["configuration"] as? [String: Any],
                let name = configuration["name"] as? String
            else { continue }
            let bytes = ((image["variants"] as? [[String: Any]]) ?? [])
                .compactMap { $0["size"] as? Int }
                .reduce(0, +)
            guard bytes > 0 else { continue }
            let gigabytes = LinuxContainerCLI.wholeGigabytes(bytes: Double(bytes))
            for form in nameForms(of: name) { sizes[form] = gigabytes }
        }
        return sizes
    }

    /// The name forms one image can be listed under: the JSON's fully
    /// qualified reference plus what `container image list -q` prints for
    /// it (registry — and then the default `library/` — prefix dropped).
    static func nameForms(of reference: String) -> [String] {
        var forms = [reference]
        var path = reference.split(separator: "/")
        guard path.count > 1 else { return forms }
        let first = path[0]
        if first.contains(".") || first.contains(":") || first == "localhost" {
            path.removeFirst()
            forms.append(path.joined(separator: "/"))
        }
        if path.count > 1, path[0] == "library" {
            path.removeFirst()
            forms.append(path.joined(separator: "/"))
        }
        return forms
    }

    /// Removes one local image (`container image delete`); an image that is
    /// already gone is success.
    public func deleteImage(named name: String) async throws {
        try await cli.deleteImage(name)
    }

    func run(_ argv: [String], timeout: TimeInterval = 120) async throws -> ShellResult {
        try await shell.run(argv, cwd: nil, timeout: timeout)
    }
}

enum RuntimeWatchError: LocalizedError {
    case registrationFailed(vm: String, stderr: String)
    case registrationTimeout(vm: String)

    var errorDescription: String? {
        switch self {
        case .registrationFailed(let vm, let stderr):
            return "runner registration failed in \(vm): \(LogRedactor.head(stderr, limit: 300))"
        case .registrationTimeout(let vm):
            return "runner in \(vm) did not start/register within the boot timeout"
        }
    }
}
