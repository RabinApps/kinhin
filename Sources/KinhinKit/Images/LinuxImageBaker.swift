import Foundation

/// Options shared by every Linux container image bake (Docker and Apple
/// container).
public struct LinuxImageOptions {
    public var image: String
    public var target: String
    public var user: String
    /// Managed toolchains (`toolchains:` config section) baked after the
    /// runner agents install, before the image is committed. nil = none.
    public var toolchains: KinhinConfig.ToolchainsConfig?
    /// Timeout for the managed toolchain install exec (seconds) —
    /// installing heavy toolchains is slow.
    var toolchainTimeout: TimeInterval
    /// Time limit of every bake step (seconds), from `image_bake_timeout` or `--timeout`; it replaces the default of
    /// each. nil = the defaults.
    public var stepTimeout: TimeInterval?
    /// Forges that count as having a stored token, replacing the Keychain
    /// probe (tests). nil = probe the Keychain for every forge.
    public var storedTokens: Set<ForgeID>?
    /// Architecture of the image being baked. Anything but arm64 (native on
    /// Apple Silicon) runs under emulation: Rosetta for Linux on Apple
    /// `container`, the provider's emulation on Docker.
    public var platform: LinuxPlatform
    /// Install Docker when the base image lacks it (`container.docker`).
    public var docker: Bool
    /// Host path of the user provision script (`provision_script` / `--provision-script`), run as root in
    /// the image after the managed toolchains. nil = none.
    public var provisionScriptPath: String?
    /// Timeout for the provision script exec (seconds).
    var provisionTimeout: TimeInterval
    /// Where a finished bake records what it installed; nil records nothing.
    public var bakedImages: BakedImageStore?

    public init(
        image: String, target: String, user: String = "admin", toolchains: KinhinConfig.ToolchainsConfig? = nil,
        toolchainTimeout: TimeInterval = 1800, storedTokens: Set<ForgeID>? = nil,
        platform: LinuxPlatform = .native, docker: Bool = false, provisionScriptPath: String? = nil,
        provisionTimeout: TimeInterval = 1800, stepTimeout: TimeInterval? = nil
    ) {
        self.stepTimeout = stepTimeout
        self.provisionScriptPath = provisionScriptPath
        self.provisionTimeout = provisionTimeout
        self.platform = platform
        self.docker = docker
        self.image = image
        self.target = target
        self.user = user
        self.toolchains = toolchains
        self.toolchainTimeout = toolchainTimeout
        self.storedTokens = storedTokens
    }
}

extension LinuxImageOptions {
    /// Default limit of a step that downloads, installs or writes a whole image, the same as an Apple container build.
    /// Never the shell's own 120 s: a slow machine needs longer for `apt-get` alone.
    static let defaultStepTimeout: TimeInterval = 1800

    /// The limit of the image start (which may pull the base), the agent install and the commit.
    var baseStepLimit: TimeInterval { stepTimeout ?? Self.defaultStepTimeout }
    var toolchainLimit: TimeInterval { stepTimeout ?? toolchainTimeout }
    var provisionLimit: TimeInterval { stepTimeout ?? provisionTimeout }

    /// Base image for re-baking `configured` in place. A rebuild starts from the
    /// previous bake so it stays incremental, but the first bake has nothing
    /// local to start from, and `configured` is only a name kinhin gives its
    /// own output — not something a registry has. Fall back to `fallback`.
    public static func baseImage(
        configured: String, localImages: [String], fallback: String = LinuxBaseImage.defaultReference
    ) -> String {
        let present = localImages.contains { $0 == configured || $0.hasPrefix("\(configured):") }
        return present ? configured : fallback
    }
}

extension ShellResult {
    /// `failureExcerpt` for a bake step. A step stopped at its limit says so and how to allow more: all the runtime's
    /// CLI prints then is "context canceled".
    func bakeFailure(limit: TimeInterval) -> String {
        guard timedOut else { return failureExcerpt }
        return "timed out after \(TaskDuration.format(limit)); allow more with `image_bake_timeout:` in the config or "
            + "`kinhin image prepare --timeout`" + (stderr.isEmpty ? "" : " (\(failureExcerpt))")
    }
}

/// The scratch-container bake behind `DockerImagePreparer`, and the install
/// scripts `ContainerImagePreparer` reuses: boot a scratch container from the base image
/// with the host toolchain cache bind-mounted, inject the token-gated runner
/// agents, optionally bake managed toolchains, commit to the target tag, and
/// remove the scratch container. Only the CLI verbs and the commit step differ
/// per backend, so those live in `Backend`.
struct LinuxImageBaker: Sendable {
    struct Backend: Sendable {
        /// Log component, e.g. "docker-image".
        let logTag: String
        /// Human noun for log lines, e.g. "docker".
        let displayName: String
        let binary: String
        /// Verb that force-removes a container ("rm" for docker, "delete" for container).
        let removeVerb: String
        /// Turns the scratch container into the tagged target image.
        let commit:
            (
                @Sendable (_ shell: ShellRunning, _ scratch: String, _ target: String, _ timeout: TimeInterval)
                    async throws -> Void
            )
        /// What a non-native bake warns about the emulation it runs under.
        var emulationNotice = LinuxPlatform.emulationNotice
    }

    let shell: ShellRunning
    let backend: Backend

    func prepare(_ options: LinuxImageOptions, versions: RunnerVersionResolver.Versions) async throws -> String {
        let tag = backend.logTag
        // Cancel at the first phase boundary; the long shell calls below are
        // killed by `Shell` when the caller is cancelled, and the scratch
        // container is then removed by the uncancelled cleanup path.
        try Task.checkCancellation()
        // Token-gated provisioning: identical policy to the VM path.
        let selection = try AgentSelection(override: options.storedTokens)

        let script = try Self.installScript(options, selection: selection, versions: versions, tag: tag)
        let bin = backend.binary
        // Validate the user script up front: a broken path must fail before the image pull, not after it.
        let provision = try Self.resolveProvisionScript(options.provisionScriptPath, tag: tag)

        // Cache upkeep: sweep stale entries before this bake writes through
        // the cache (noop unless age/size limits trip).
        ToolchainCachePruner().prune(policy: ToolchainCachePolicy(from: nil), minInterval: 3600)

        // Always bind-mount the host toolchain cache into the scratch
        // container: every prepare write-through (apt, mise, npm) lands in
        // one cache that later bakes and runner containers reuse. A configured cache whose volume is away stops the
        // bake instead of mounting a directory on the internal disk.
        try StoragePreflight.live.requireReady(.toolchainCache)
        do {
            try FileManager.default.createDirectory(at: Paths.toolchainCache, withIntermediateDirectories: true)
        } catch {
            Log.warn(tag, "could not create toolchain cache dir (\(error.localizedDescription)); continuing without it")
        }

        // 1. Boot a scratch container from the base image, with the host
        //    cache bind-mounted (`<bin> run -v host:guest`).
        let scratch = ImagePreparer.scratchPrefix + String(Int(Date().timeIntervalSince1970))
        Log.info(tag, "starting scratch container from \(options.image) (host toolchain cache bind-mounted)")
        var startArgv = [bin, "run", "--detach"]
        // Native arm64 keeps the argv unchanged; anything else is pinned
        // explicitly so the scratch container (and the committed image) match.
        if options.platform != .native {
            Log.warn(tag, backend.emulationNotice)
            startArgv += ["--platform", options.platform.rawValue]
        }
        startArgv += [
            "--volume", ToolchainCacheMount.volumeSpec(host: Paths.toolchainCache.path),
            // POSIX sh, not bash: minimal non-Debian images (Alpine) have no bash,
            // and the apt-get check below should be what rejects them, clearly.
            "--name", scratch, options.image,
            "/bin/sh", "-c", "while true; do sleep 3600; done",
        ]
        let limit = options.baseStepLimit
        let removeVerb = backend.removeVerb
        do {
            // Inside the cleanup's reach: a CLI stopped mid-start (time limit, cancel) can leave a container that the
            // daemon still creates.
            let started = try await shell.run(startArgv, cwd: nil, timeout: limit)
            // Fail here, with the CLI's own reason (missing image, registry
            // auth, ...), instead of polling exec for two minutes.
            guard started.succeeded else {
                // CLIs print progress before the error; the last line is the reason.
                let lines = LogRedactor.maskedEnd(started.stderr).split(whereSeparator: \.isNewline)
                let reason =
                    started.timedOut
                    ? started.bakeFailure(limit: limit) : String((lines.last ?? "no error output").suffix(500))
                throw ImageError.containerProvisioningFailed(
                    "could not start a container from '\(options.image)': \(reason)")
            }

            // 2. Wait until it answers exec.
            try await waitUntilReady(scratch)

            // The install scripts below use apt-get; say so now instead of
            // failing after a long download on an Alpine or Fedora base.
            let apt = try await shell.run([bin, "exec", scratch, "/bin/sh", "-c", "command -v apt-get"])
            guard apt.succeeded else {
                throw ImageError.containerProvisioningFailed(
                    "'\(options.image)' isn't Debian/Ubuntu-based — kinhin's install scripts need apt-get. Pick a Debian or Ubuntu base image."
                )
            }

            // 3. Inject the agents.
            Log.info(tag, "installing runner agents")
            let exec = try await shell.run(
                [bin, "exec", scratch, "/bin/bash", "-lc", script], cwd: nil, timeout: limit)
            guard exec.succeeded else {
                throw ImageError.containerProvisioningFailed(exec.bakeFailure(limit: limit))
            }

            // 4. Managed toolchains (toolchains: config): install + pin via
            //    the catalog, with the cache bind mount visible at the guest
            //    path. Failure aborts the bake so the previous target image
            //    stays intact.
            if let toolchains = options.toolchains {
                try await bakeToolchains(toolchains, timeout: options.toolchainLimit, into: scratch)
            }

            // 5. The user provision script, after the managed toolchains. Failure aborts the bake
            //    so the previous target image stays intact.
            if let provision {
                try await bakeProvisionScript(provision, timeout: options.provisionLimit, into: scratch)
            }

            // 6. Commit the filesystem to the target tag.
            Log.info(tag, "committing target image \(options.target)")
            try await backend.commit(shell, scratch, options.target, limit)
        } catch {
            // Uncancelled (a fresh task): from a cancelled task `Shell` would
            // refuse the rm, and cancellation must not leak the scratch
            // container — same rule as the VM bake.
            if error is CancellationError {
                Log.info(tag, "bake cancelled — scratch container removed; the previous image was not modified")
            }
            try await withoutCancellation {
                await Self.removeScratch(scratch, tag: tag, binary: bin, verb: removeVerb, shell: shell)
            }
            throw error
        }

        // 7. Clean up the scratch container (uncancelled for the same reason).
        try await withoutCancellation {
            await Self.removeScratch(scratch, tag: tag, binary: bin, verb: removeVerb, shell: shell)
        }
        Log.info(tag, "prepared \(backend.displayName) image '\(options.target)' is ready")
        return options.target
    }

    /// The install script both backends run as root in the base image: CI
    /// prerequisites, optionally Docker, one install per forge agent, and the
    /// `kinhin-toolchain` helper.
    static func installScript(
        _ options: LinuxImageOptions, selection: AgentSelection, versions: RunnerVersionResolver.Versions, tag: String
    ) throws -> String {
        var lines: [String] = []
        // What every CI job needs (`ciPrerequisiteTools`) even though no agent
        // download installs it. First, under its own `set -e`, so a failed
        // apt breaks the bake instead of shipping an image without them.
        lines.append(
            "set -euo pipefail\n"
                + RunnerBootstrap.linuxPrerequisitesScript(
                    tools: RunnerBootstrap.ciPrerequisiteTools + RunnerBootstrap.linuxContainerStepTools,
                    libraries: RunnerBootstrap.ciPrerequisiteLibraries))
        if options.docker {
            lines.append("set -euo pipefail\n" + RunnerBootstrap.linuxDockerInstallScript())
        }
        lines += selection.installScripts(versions: versions, tag: tag) { agent in
            agent.bake.container(versions, options.platform)
        }
        lines.append(
            try RunnerBootstrap.toolchainHelperInstallScript(
                platform: .linux, mountPath: ToolchainCacheMount.linuxGuestPath))
        return lines.joined(separator: "\n\n")
    }

    /// The managed-toolchains (`toolchains:` config) install script, logging what it will install.
    static func managedToolchainsScript(_ toolchains: KinhinConfig.ToolchainsConfig, tag: String) -> String {
        let selection = ToolchainCatalog.selection(
            from: toolchains, platform: .linux, mountPath: ToolchainCacheMount.linuxGuestPath)
        Log.info(
            tag,
            "installing managed toolchains (\(selection.miseSpecs.count) mise spec(s), \(selection.aptPackages.count) apt package(s), \(selection.npmPackages.count) npm global(s); \(selection.skippedEntries.count) macOS-only entr(y/ies) skipped)"
        )
        return RunnerBootstrap.linuxManagedToolchainsInstallScript(
            selection: selection, mountPath: ToolchainCacheMount.linuxGuestPath)
    }

    private func bakeToolchains(
        _ toolchains: KinhinConfig.ToolchainsConfig, timeout: TimeInterval, into scratch: String
    ) async throws {
        let tag = backend.logTag
        let managed = Self.managedToolchainsScript(toolchains, tag: tag)
        let provisioned = try await shell.run(
            [backend.binary, "exec", scratch, "/bin/bash", "-lc", managed], cwd: nil, timeout: timeout)
        guard provisioned.succeeded else {
            throw ImageError.containerProvisioningFailed(
                "managed toolchain install failed: \(provisioned.bakeFailure(limit: timeout))")
        }
        let tail = LogRedactor.tail(provisioned.stdout.trimmingCharacters(in: .whitespacesAndNewlines), limit: 400)
        if !tail.isEmpty {
            Log.info(tag, "managed toolchain output (tail): \(tail)")
        }
        Log.info(tag, "managed toolchains baked into the image")
    }

    /// Reads the user provision script (the same validation as the VM path) and logs that it will be baked.
    static func resolveProvisionScript(_ path: String?, tag: String) throws -> (path: String, content: String)? {
        // `ImagePreparer.resolveProvisionScript` reads a blank path as "no script", which is right for an unset
        // key but would let a blank `--provision-script ""` silently replace a configured script. nil stays "none".
        if let path, path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ImageError.provisionScriptUnreadable(path: path, reason: "path is empty")
        }
        let script = try ImagePreparer.resolveProvisionScript(path)
        if let script { Log.info(tag, "user provision script will be baked: \(script.path)") }
        return script
    }

    /// Runs the user provision script verbatim (base64-embedded, like the VM path) in the scratch container.
    private func bakeProvisionScript(
        _ script: (path: String, content: String), timeout: TimeInterval, into scratch: String
    ) async throws {
        let tag = backend.logTag
        Log.info(tag, "running user provision script: \(script.path)")
        let wrapper = ImagePreparer.provisionWrapperScript(
            contentBase64: Data(script.content.utf8).base64EncodedString())
        // The wrapper carries the whole script, which may hold a private-package token: feed it on stdin, never as an
        // argv element, which `ps` lists for the length of the step.
        let result = try await shell.run(
            [backend.binary, "exec", "-i", scratch, "/bin/bash", "-l", "-s"], input: Data(wrapper.utf8), cwd: nil,
            timeout: timeout)
        guard result.succeeded else {
            throw ImageError.containerProvisioningFailed(
                "user provision script failed: \(result.bakeFailure(limit: timeout))")
        }
        let tail = LogRedactor.tail(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), limit: 400)
        if !tail.isEmpty { Log.info(tag, "provision script output (tail): \(tail)") }
        Log.info(tag, "user provision script baked into the image")
    }

    /// Force-removes the scratch container. `tag`, `binary` and `verb` are
    /// passed explicitly so the call stays `@Sendable` without capturing the
    /// (non-Sendable) backend.
    private static func removeScratch(
        _ scratch: String, tag: String, binary: String, verb: String, shell: ShellRunning
    ) async {
        await bestEffortAsync(tag, "removing scratch container \(scratch)") {
            _ = try await shell.run([binary, verb, "--force", scratch])
        }
    }

    /// Polls `<bin> exec true` until the scratch container accepts exec.
    func waitUntilReady(_ id: String, timeout: TimeInterval = 120, pollInterval: TimeInterval = 2) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let probe = try await shell.run([backend.binary, "exec", id, "/bin/true"])
            if probe.succeeded { return }
            try await Task.sleep(for: .seconds(pollInterval))
        }
        throw ImageError.containerProvisioningFailed(
            "scratch container never became ready for exec within \(Int(timeout))s")
    }
}
