import Foundation

/// The Docker-compatible CLI both Linux container runtimes drive — `docker`
/// and Apple's `container` take the same run/exec/start flags and differ only
/// in a few verbs (the `Dialect`). `DockerRuntime` and `AppleContainerRuntime`
/// keep their health probes and public surface; everything a runner
/// container goes through (provision, registration, readiness, teardown,
/// enumeration) lives here once.
struct LinuxContainerCLI: Sendable {
    /// Where the two CLIs differ.
    struct Dialect: Sendable {
        /// Log tag ("docker", "container").
        let tag: String
        /// Lists containers: `docker ps` / `container list`.
        let listVerb: String
        /// Removes a container: `docker rm` / `container delete`.
        let removeVerb: String
        /// Flags that make the list command print one container *name* per line
        /// (`docker ps --quiet` prints ids, which never match the `kinhin-` names).
        let listNameArguments: [String]
        /// Lists local image references, one per line.
        let imageListArguments: [String]
        /// Removes one local image (`docker image rm` / `container image delete`).
        let imageRemoveArguments: [String]
        /// Extra `run` flags (Docker's `--platform`).
        let runFlags: [String]
        /// Shown in the provision log line (Docker's platform).
        let shapeNote: String?
        /// Extra flags a hardened container takes on this CLI (Docker's `--security-opt no-new-privileges`).
        var hardeningFlags: [String] = []
        /// What `runner_sandbox` needs to make namespaces. Only for a runtime whose container is its own microVM: on
        /// a shared kernel the capability would weaken the container, so registration fails closed instead.
        var sandboxFlags: [String] = []
    }

    let shell: ShellRunning
    let bin: String
    let dialect: Dialect
    /// Linux image baked with the runner agents.
    let image: String
    let cpus: Int
    let memoryBytes: Int64
    /// The pool's own `run` flags, after kinhin's and the dialect's (`AppleContainerRuntime.poolRunFlags`).
    var poolRunFlags: [String] = []
    /// Start `dockerd` inside the container before the runner registers (`container.docker`).
    var startsDocker = false
    /// Route `docker build` through a buildx builder once dockerd answers: dockerd runs under Rosetta in an amd64
    /// container, where its built-in BuildKit cannot run a build step (`RunnerBootstrap.linuxDockerBuilderScript`).
    var buildsThroughBuildxBuilder = false
    /// dockerd's data root is a persistent volume from earlier jobs (`DockerBuildCacheVolumes`): once it answers, the
    /// containers, networks and volumes the last job left are removed (`RunnerBootstrap.linuxDockerLeftoversScript`).
    var keepsDockerState = false
    /// The image copes with a read-only root filesystem (`ContainerHardening.readOnlyRoot`). No baked image does yet.
    var readOnlyRootSupported = false
    /// Set when this pool may not start a `strict` container at all.
    var strictRefusal: StrictRefusal?
    /// Gives each `strict` container a network of its own; nil = this CLI's containers stay on its default network.
    var networks: ContainerNetworks?
    /// Keeps each `strict` container off this machine, the LAN and other private ranges; nil = none (tests).
    var firewall: GuestFirewall?
    /// Private cache layers; nil = live ones over `shell`.
    var cacheLayerStore: ToolchainCacheLayers?
    /// The user-space kernel a `strict` container runs under (`docker.runtime_sandbox`); nil = the host kernel. Only
    /// the Docker dialect sets it: Apple `container` has no runtime option to pass it to.
    var sandbox: ContainerSandbox?
    /// Whether the sandbox's binary is installed on this host (tests inject).
    var sandboxAvailable: @Sendable () -> Bool = { ContainerSandbox.gvisor.isInstalled }

    private var cacheLayers: ToolchainCacheLayers { cacheLayerStore ?? ToolchainCacheLayers(shell: shell) }

    /// The CPUs and memory a container for `route` gets: what its job asked for, else this pool's.
    func sized(for route: RepoRoute) -> (cpus: Int, memoryBytes: Int64) {
        (route.size?.cpu ?? cpus, route.size.map { Int64($0.memoryGB) * 1_073_741_824 } ?? memoryBytes)
    }

    // MARK: - Provision

    /// Starts the runner container (or restarts an existing one: recovery).
    func provision(id: String, route: RepoRoute, extraRunFlags: [String] = []) async throws {
        let isStrict = route.isolation.mode == .strict
        if isStrict, let strictRefusal { throw strictRefusal }
        // Refused before anything starts: a container with no sandbox would be the shared kernel the user asked to avoid.
        if isStrict, let sandbox, !sandboxAvailable() { throw ContainerSandboxMissing(sandbox: sandbox) }
        if try await containerIDs(all: true).contains(id) {
            Log.info(id, "container already exists; starting it (recovery)")
            try await require(run([bin, "start", id]), "starting container \(id)")
            // A new network namespace has none of the rules, and an earlier build may have made it without them.
            if isStrict { try await enforceFirewall(id) }
            return
        }
        let (cpus, memoryBytes) = sized(for: route)
        let shape = ["\(cpus) vCPU", "\(memoryBytes / 1_073_741_824) GB"] + [dialect.shapeNote].compactMap { $0 }
        Log.info(id, "starting Linux container from \(image) (\(shape.joined(separator: ", ")))")
        var argv = [bin, "run", "--detach"]
        // Opt-in shared cache: bind-mount the host toolchain cache so per-job
        // installs reuse warm downloads, scoped to the project like tart's share.
        // The shared cache is a seed: the container gets a private clone, never the cache itself (`isolation: none`
        // keeps the writable mount).
        switch route.cacheAccess {
        case .off:
            break
        case .writable:
            let host = ToolchainCacheMount.hostDirectory(scope: route.cacheScope)
            argv += ["--volume", ToolchainCacheMount.volumeSpec(host: host.path)]
        case .seeded:
            let layer = try await cacheLayers.prepare(id: id, scope: route.cacheScope, origin: route.isolation.origin)
            argv += ["--volume", ToolchainCacheMount.volumeSpec(host: layer.path)]
        }
        argv +=
            ["--name", id, "--cpus", String(cpus), "--memory", "\(memoryBytes / 1_048_576)M"] + dialect.runFlags
            + poolRunFlags
        argv += extraRunFlags
        if route.runnerSandbox { argv += dialect.sandboxFlags }
        if isStrict, let sandbox { argv += sandbox.runFlags }
        let hardening = ContainerHardening.resolve(
            policy: route.isolation, startsDocker: startsDocker, readOnlyRootSupported: readOnlyRootSupported,
            extraFlags: dialect.hardeningFlags)
        if let hardening { argv += hardening.arguments }
        // Before the container: without its firewall and its own network a strict one does not start.
        if isStrict, let firewall { argv += try await firewall.runFlags() }
        let network = isStrict ? networks : nil
        if let network { argv += ["--network", try await network.create(for: id)] }
        argv += [
            "--rm",  // a container that stops (crash, engine kill) removes itself
            image,
            "/bin/bash", "-lc", "while true; do sleep 3600; done",
        ]
        do {
            try await require(run(argv), "starting a container from \(image)")
        } catch {
            // Teardown and the orphan sweep come back to one this cannot remove (a half-made container holds it).
            await bestEffortAsync(id, "removing its network") {
                try await withoutCancellation { try await network?.remove(for: id) }
            }
            throw error
        }
        if isStrict { try await enforceFirewall(id) }
    }

    /// Loads and checks the firewall of the running container `id`; one it does not hold in is removed, and the
    /// error thrown: nothing of a job may run in it.
    private func enforceFirewall(_ id: String) async throws {
        guard let firewall else { return }
        do {
            try await firewall.enforce(id)
        } catch {
            await bestEffortAsync(id, "removing the container its firewall does not hold in") {
                try await withoutCancellation { try await teardown(id: id) }
            }
            throw error
        }
    }

    // MARK: - Registration

    /// The Linux bootstrap script for the forge, run inside the container. `dockerDaemonJSON`, when given, is written to
    /// `/etc/docker/daemon.json` before dockerd starts (the Docker Hub cache's mirror, merged into the image's file).
    func registrationScript(
        forge: Forge, token: String, runnerTokens: [String: String], name: String,
        runnerCount: Int, route: RepoRoute, labels: [String]?, dockerDaemonJSON: String? = nil
    ) throws -> String {
        // Linux platform: macOS-only entries (brew, fvm, CocoaPods) never appear.
        let selection = route.toolchains.map { ToolchainCatalog.selection(from: $0, platform: .linux) }
        let cachePrefix = RunnerBootstrap.cachePrefix(
            mounted: route.cacheAccess != .off, selection: selection, mountPath: ToolchainCacheMount.linuxGuestPath)
        let request = RegistrationRequest(
            forge: forge, token: token, runnerTokens: runnerTokens, name: name, runnerCount: runnerCount,
            route: route, labels: labels)
        // Docker first: a runner must not take a job before its daemon answers.
        let daemonConfig = dockerDaemonJSON.map { RunnerBootstrap.linuxDockerDaemonConfigScript(json: $0) + "\n\n" }
        let builder = buildsThroughBuildxBuilder ? RunnerBootstrap.linuxDockerBuilderScript() + "\n\n" : ""
        let leftovers = keepsDockerState ? RunnerBootstrap.linuxDockerLeftoversScript() + "\n\n" : ""
        let dockerPrefix =
            startsDocker
            ? (daemonConfig ?? "") + RunnerBootstrap.linuxDockerDaemonScript() + "\n\n" + leftovers + builder : ""
        return dockerPrefix + cachePrefix
            + (try forge.credentials.forge.descriptor.registrationScript(for: .linuxContainer, request))
    }

    /// Runs a script inside the running container (`exec`), which surfaces
    /// the script's exit status directly — the exec analogue of SSH.
    func exec(_ id: String, _ script: String, timeout: TimeInterval = 600) async throws -> ShellResult {
        // `-i` + a login shell reading stdin: the script (registration tokens
        // included) stays out of the docker/container CLI's argv.
        try await shell.run(
            [bin, "exec", "-i", id, "/bin/bash", "-ls"], input: Data(script.utf8), cwd: nil, timeout: timeout)
    }

    /// `exec`, handing stdout to `onOutput` as the script writes it (the live step-output tail).
    func stream(
        _ id: String, _ script: String, timeout: TimeInterval, onOutput: @escaping @Sendable (String) -> Void
    ) async throws {
        _ = try await shell.run(
            [bin, "exec", "-i", id, "/bin/bash", "-ls"], input: Data(script.utf8), cwd: nil, timeout: timeout,
            onStdout: onOutput)
    }

    /// Polls until the container is running so `exec` can proceed.
    func awaitRunning(_ id: String, timeout: TimeInterval, pollInterval: TimeInterval = 1) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try Task.checkCancellation()
            if try await containerIDs(all: false).contains(id) { return }
            try await Task.sleep(for: .seconds(pollInterval))
        }
        throw RuntimeWatchError.registrationTimeout(vm: id)
    }

    // MARK: - Teardown

    /// Removes the container. `--rm` usually got there first, so an already
    /// missing container is fine; any other failure is thrown.
    func teardown(id: String) async throws {
        do {
            let result = try await run([bin, dialect.removeVerb, "--force", id])
            let gone =
                result.stderr.localizedCaseInsensitiveContains("no such container")
                || result.stderr.localizedCaseInsensitiveContains("not found")
            if !gone { try require(result, "removing container \(id)") }
            await cacheLayers.discard(id: id)
            try await networks?.remove(for: id)
        } catch is CancellationError {
            return
        } catch {
            Log.warn(id, "removing container failed: \(error.localizedDescription)")
            throw error
        }
    }

    // MARK: - Enumeration

    /// Container ids known to the CLI (`all`: stopped ones too). Throws when
    /// the CLI fails: a dead daemon must not read as "no containers".
    func containerIDs(all: Bool) async throws -> [String] {
        let argv = [bin, dialect.listVerb] + (all ? ["--all"] : []) + dialect.listNameArguments
        let result = try await run(argv)
        try require(result, "listing containers")
        return result.outputLines
    }

    /// Running, stopped (exited but not removed) or gone. A `--rm` container
    /// that exited is removed, so it reads as gone.
    func state(id: String) async throws -> InstanceState {
        if try await containerIDs(all: false).contains(id) { return .running }
        return try await containerIDs(all: true).contains(id) ? .stopped : .gone
    }

    /// Local image references (the checklist's image row and the doctor);
    /// empty, with a warning, when the CLI can't list them.
    func localImageNames() async -> [String] {
        do {
            return try await listImageNames()
        } catch {
            Log.warn(dialect.tag, "could not list images: \(error.localizedDescription)")
            return []
        }
    }

    /// The local image names; throws when the CLI cannot list them, so a caller can tell "none" from "unknown".
    func listImageNames() async throws -> [String] {
        let result = try await run([bin] + dialect.imageListArguments)
        try require(result, "listing images")
        return result.outputLines
    }

    /// Disk usage of local images in whole GB, from the CLI's own size
    /// listing (`arguments`) parsed by the runtime (`parse`: the two CLIs
    /// print different formats). Empty when the CLI can't say: the inventory
    /// rows then read "—", never a wrong number.
    func localImageSizes(arguments: [String], parse: (String) -> [String: Int]) async -> [String: Int] {
        do {
            let result = try await run([bin] + arguments)
            guard result.succeeded else { return [:] }
            return parse(result.stdout)
        } catch {
            Log.warn(dialect.tag, "could not list image sizes: \(error.localizedDescription)")
            return [:]
        }
    }

    /// Which containers run from which image, from the CLI's own listing of every container, stopped ones too and
    /// whoever made them (`arguments`, parsed by the runtime into `(container, image reference)` pairs). Keyed by every
    /// name the image can be listed under (`referenceForms`). Throws when the CLI fails: "nobody uses it" would be a guess.
    func containerImageUsers(
        arguments: [String], parse: (String) throws -> [(container: String, image: String)]
    ) async throws -> [String: [String]] {
        let result = try await run([bin] + arguments)
        try require(result, "listing containers")
        var users: [String: [String]] = [:]
        for (container, image) in try parse(result.stdout) {
            for form in Self.referenceForms(image) { users[form, default: []].append(container) }
        }
        return users.mapValues { Array(Set($0)).sorted() }
    }

    /// The names one image reference can be listed under: the reference itself, with and without a registry or
    /// `library/` prefix, and with the implied `:latest` spelled out (`docker ps` prints `alpine`, `docker images` `alpine:latest`).
    static func referenceForms(_ reference: String) -> [String] {
        var forms = AppleContainerRuntime.nameForms(of: reference)
        let last = reference.split(separator: "/").last.map(String.init) ?? reference
        if !last.contains(":"), !last.contains("@") {
            forms += forms.map { $0 + ":latest" }
        }
        return forms
    }

    /// A byte count as whole GB, rounded to nearest but never 0 for an image
    /// that exists (a row that says "0 GB" reads as broken, not small).
    static func wholeGigabytes(bytes: Double) -> Int {
        max(1, Int((bytes / 1_000_000_000).rounded()))
    }

    /// Removes one local image reference. An image that is already gone is
    /// success — deleting is idempotent, like `teardown`.
    func deleteImage(_ name: String) async throws {
        let result = try await run([bin] + dialect.imageRemoveArguments + [name])
        let gone =
            result.stderr.localizedCaseInsensitiveContains("no such image")
            || result.stderr.localizedCaseInsensitiveContains("not found")
            || result.stderr.localizedCaseInsensitiveContains("does not exist")
        guard result.succeeded || gone else {
            throw ContainerManagerError.commandFailed(
                what: "\(dialect.tag): removing image \(name)", stderr: result.failureExcerpt)
        }
    }

    func run(_ argv: [String], timeout: TimeInterval = 120) async throws -> ShellResult {
        try await shell.run(argv, cwd: nil, timeout: timeout)
    }

    private func require(_ result: ShellResult, _ what: String) throws {
        guard result.succeeded else {
            throw ContainerManagerError.commandFailed(what: "\(dialect.tag): \(what)", stderr: result.stderr)
        }
    }
}
