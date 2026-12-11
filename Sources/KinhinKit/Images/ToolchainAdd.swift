import Foundation

/// `kinhin toolchains add`: puts tools in one image's `toolchains:` and installs them on the instances of it that
/// are running, without rebaking. The install runs as the guest's own user (the one the bake runs as), so Homebrew
/// works and runner users still cannot write it.
public struct ToolchainAdd: Sendable {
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
                title: "image \(config.image)", prepareCommand: "kinhin image prepare",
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
                    prepareCommand: "kinhin image prepare --image \(pool)", existing: image.toolchains ?? .init()))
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
                        prepareCommand: "kinhin image prepare --container --pool \(pool)",
                        existing: named.toolchains ?? .init()))
            } else if pool == "container", container.pools.isEmpty {
                matches.append(
                    Target(
                        kind: .containerSection, platform: .linux, title: "the container image",
                        prepareCommand: "kinhin image prepare --container", existing: container.toolchains ?? .init()))
            }
        }
        if let docker = config.docker, pool == "docker" {
            matches.append(
                Target(
                    kind: .docker, platform: .linux, title: "the Docker image",
                    prepareCommand: "kinhin image prepare --docker", existing: docker.toolchains ?? .init()))
        }
        guard let match = matches.first else { throw ToolchainAddError.usage("no pool '\(pool)': \(choices)") }
        guard matches.count == 1 else {
            throw ToolchainAddError.usage("'\(pool)' names both \(matches.map(\.title).joined(separator: " and "))")
        }
        return match
    }

    // MARK: - Selection

    /// What the config holds afterwards, and the part of it to install now.
    struct Plan: Equatable {
        var merged: KinhinConfig.ToolchainsConfig
        var requested: KinhinConfig.ToolchainsConfig
    }

    /// Adds `ids` (`id` or `id@version`, catalog tools and stacks only) to `existing`. A new version replaces the
    /// listed one; a bare id keeps the version already listed.
    static func plan(
        adding ids: [String], to existing: KinhinConfig.ToolchainsConfig, platform: ToolchainPlatform
    ) throws -> Plan {
        var plan = Plan(merged: existing, requested: .init(releases: existing.releases))
        var unknown: [String] = []
        for spec in ids {
            let (id, version) = ToolchainStack.splitSpec(spec)
            let tool = ToolchainCatalog.tool(id: id)
            let stack = tool == nil ? ToolchainCatalog.stack(id: id) : nil
            guard let platforms = tool?.platforms ?? stack?.platforms else {
                unknown.append(id)
                continue
            }
            guard platforms.contains(platform) else {
                throw ToolchainAddError.usage("\(id) does not install on \(platform == .macOS ? "macOS" : "Linux")")
            }
            let key: WritableKeyPath<KinhinConfig.ToolchainsConfig, [String]?> = tool != nil ? \.specs : \.stacks
            var entries = plan.merged[keyPath: key] ?? []
            var entry = spec
            if let index = entries.firstIndex(where: { ToolchainStack.splitSpec($0).id == id }) {
                if version == nil { entry = entries[index] }
                entries[index] = entry
            } else {
                entries.append(entry)
            }
            plan.merged[keyPath: key] = entries
            var requested = plan.requested[keyPath: key] ?? []
            requested.removeAll { ToolchainStack.splitSpec($0).id == id }
            plan.requested[keyPath: key] = requested + [entry]
        }
        guard unknown.isEmpty else {
            throw ToolchainAddError.usage(
                "unknown toolchain id: \(unknown.joined(separator: ", ")) (see: kinhin toolchains)")
        }
        return plan
    }

    // MARK: - Config

    /// The config text with `merged` in the target's `toolchains:`. A pool that inherits the section's block gets a
    /// block of its own, holding the inherited entries too, since a pool's block replaces the section's.
    static func updatedYAML(_ yaml: String, target: Target, merged: KinhinConfig.ToolchainsConfig) throws -> String {
        guard merged != target.existing else { return yaml }
        let paths: [[ToolchainsConfigEditor.Step]]
        switch target.kind {
        case .defaultImage: paths = [[]]
        case .image(let name): paths = [[.key("images"), .named(name)]]
        case .containerSection: paths = [[.key("container")]]
        case .containerPools(let names): paths = names.map { [.key("container"), .key("pools"), .key($0)] }
        case .docker: paths = [[.key("docker")]]
        }
        return try paths.reduce(yaml) { try ToolchainsConfigEditor.set(merged, at: $1, in: $0) }
    }

    // MARK: - Instances

    /// An instance the tools could not be installed on, and why.
    public struct Skipped: Sendable, Equatable {
        public let id: String
        public let reason: String
    }

    static func instances(
        of target: Target, records: [VMRecord], config: KinhinConfig
    ) -> (running: [VMRecord], skipped: [Skipped]) {
        var running: [VMRecord] = []
        var skipped: [Skipped] = []
        let projectImages = records.compactMap(\.image).filter { image in
            image != config.image && !config.images.contains { $0.name == image }
        }
        for record in records.sorted(by: { $0.id < $1.id }) {
            let runtime = record.runtimeID ?? .tart
            let matches: Bool
            switch target.kind {
            case .defaultImage:
                matches = runtime == .tart && (record.image == nil || record.image == config.image)
                if runtime == .tart, let image = record.image, projectImages.contains(image) {
                    skipped.append(
                        Skipped(
                            id: record.id,
                            reason: "runs the per-project image \(image); add the tools under that projects: entry"))
                }
            case .image(let name):
                matches = runtime == .tart && record.image == name
            case .containerSection:
                matches = runtime == .appleContainer
            case .containerPools(let names):
                matches =
                    runtime == .appleContainer && names.contains(config.container?.pool(named: record.pool).name ?? "")
            case .docker:
                matches = runtime == .docker
            }
            guard matches else { continue }
            switch record.phase {
            case .warm, .ready, .busy: running.append(record)
            case .cloning, .booting, .registering:
                skipped.append(Skipped(id: record.id, reason: "still starting; run the command again once it is ready"))
            case .deleting, .failed:
                skipped.append(Skipped(id: record.id, reason: "\(record.phase.rawValue); it is being removed"))
            }
        }
        return (running, skipped)
    }

    // MARK: - Guest script

    /// Delimiter of the script each runner user runs.
    static let userScriptDelimiter = "KINHIN_USER_TOOLCHAINS"
    /// The most runners one guest can hold (`runners_per_vm`'s limit). An instance may have more runner users than the
    /// config asks for now, so every one is looked for.
    static let maxRunnerUsers = 8

    /// Installs `requested` as the guest's own user (system-wide tools, Homebrew and that user's mise), then gives
    /// each runner user (`kinhin-rN`) what is kept per user: mise tools, npm globals and, on macOS, gems.
    static func installScript(requested: KinhinConfig.ToolchainsConfig, target: Target) -> String {
        let platform = target.platform
        // A mount path only makes the stacks emit their version-pinned steps; no cache is exported.
        let selection = ToolchainCatalog.selection(
            from: requested, platform: platform, mountPath: platform == .macOS ? ToolchainCacheMount.guestPath : nil)
        let owner: String
        switch platform {
        case .macOS:
            owner = RunnerBootstrap.managedToolchainsInstallScript(selection: selection, mountPath: nil)
        case .linux:
            owner = RunnerBootstrap.linuxManagedToolchainsInstallScript(
                selection: selection, mountPath: nil, runsAsRoot: target.runsAsRoot ? true : nil)
        }

        var perUser = ManagedToolchainSelection()
        perUser.miseSpecs = selection.miseSpecs
        perUser.npmPackages = selection.npmPackages
        // Linux bakes gems system-wide; macOS into the user's own gem directory.
        perUser.gems = platform == .macOS ? selection.gems : []

        var lines = [owner, RunnerBootstrap.runnerUserPrelude]
        let userScript =
            perUser == ManagedToolchainSelection()
            ? nil
            : "cd \"$HOME\"\n" + RunnerBootstrap.managedToolchainsInstallScript(selection: perUser, mountPath: nil)
        for index in 1...maxRunnerUsers {
            let user = RunnerBootstrap.RunnerUser(index: index)
            var block = [
                "if id -u \(user.name) >/dev/null 2>&1; then",
                "runner_group=\"$(id -gn \(user.name))\"",
                // A user with none of a tool's directories yet gets a copy of the guest user's.
                RunnerBootstrap.toolchainHomeCopyScript(user: user),
            ]
            if let userScript {
                block.append(
                    "kinhin_as \(user.name) bash -s <<'\(userScriptDelimiter)'\n{\n\(userScript)\n} </dev/null\n"
                        + userScriptDelimiter)
            }
            block.append("fi")
            lines.append(block.joined(separator: "\n"))
        }
        // The script arrives on bash's stdin: read all of it before an installer can consume any.
        return "{\n" + lines.joined(separator: "\n\n") + "\n} </dev/null\n"
    }

    // MARK: - Run

    /// Runs a script in one instance as the user its image was baked by.
    public typealias GuestExec = @Sendable (VMRecord, String) async throws -> ShellResult

    public struct Report: Sendable {
        public let target: Target
        /// The config gained something (false when every id was already listed).
        public let configChanged: Bool
        public let updated: [String]
        public let skipped: [Skipped]

        public var isComplete: Bool { skipped.isEmpty }
    }

    let configURL: URL
    let exec: GuestExec
    let records: @Sendable () -> [VMRecord]

    public init(
        configURL: URL = Paths.config, records: @escaping @Sendable () -> [VMRecord] = { FleetStore().all },
        exec: @escaping GuestExec
    ) {
        self.configURL = configURL
        self.records = records
        self.exec = exec
    }

    /// Writes the config first (a rejected edit installs nothing), then installs on every running instance of the
    /// target. `progress` names each instance as its install starts.
    public func run(
        ids: [String], pool: String?, progress: @Sendable (String) -> Void = { _ in }
    ) async throws -> Report {
        let before = try ConfigFileEdit.read(configURL)
        let config = try ConfigLoader.parse(before)
        let target = try Self.target(named: pool, in: config)
        let plan = try Self.plan(adding: ids, to: target.existing, platform: target.platform)
        let after = try Self.updatedYAML(before, target: target, merged: plan.merged)
        if after != before {
            try ConfigFileEdit.apply(to: configURL) { _ in after }
        }

        let found = Self.instances(of: target, records: records(), config: config)
        let script = Self.installScript(requested: plan.requested, target: target)
        var updated: [String] = []
        var skipped = found.skipped
        let exec = self.exec
        await withTaskGroup(of: (String, String?).self) { group in
            for record in found.running {
                progress(record.id)
                group.addTask {
                    do {
                        let result = try await exec(record, script)
                        return (record.id, result.succeeded ? nil : result.failureExcerpt)
                    } catch {
                        return (record.id, error.localizedDescription)
                    }
                }
            }
            for await (id, failure) in group {
                if let failure {
                    skipped.append(Skipped(id: id, reason: LogRedactor.redact(failure)))
                } else {
                    updated.append(id)
                }
            }
        }
        return Report(
            target: target, configChanged: after != before, updated: updated.sorted(),
            skipped: skipped.sorted { $0.id < $1.id })
    }
}

public enum ToolchainAddError: Error, Equatable, LocalizedError {
    case usage(String)

    public var errorDescription: String? {
        switch self {
        case .usage(let message): return message
        }
    }
}

// MARK: - Production exec

extension ToolchainAdd {
    /// Longest one instance's install may take.
    static let installTimeout: TimeInterval = 1800

    /// Tart VMs are reached through the guest agent (`tart exec`), a host-to-VM channel that needs no SSH host key (the
    /// daemon's pinned key must not be rotated under it); containers through their runtime's `exec`, as root.
    public static func hostExec(tartPath: String?, shell: ShellRunning = Shell()) -> GuestExec {
        { record, script in
            let argv: [String]
            switch record.runtimeID ?? .tart {
            case .tart:
                let tart = try TartController(configuredPath: tartPath)
                argv = [tart.binary, "exec", "-i", record.id, "sudo", "-H", "-u", "admin", "/bin/bash", "-ls"]
            case .appleContainer:
                argv = [AppleContainerRuntime.resolvedBinaryPath, "exec", "-i", record.id, "/bin/bash", "-ls"]
            case .docker:
                argv = [DockerRuntime.resolvedBinaryPath, "exec", "-i", record.id, "/bin/bash", "-ls"]
            case .host:
                throw ToolchainAddError.usage("host runners use the Mac's own tools")
            }
            return try await shell.run(argv, input: Data(script.utf8), cwd: nil, timeout: installTimeout)
        }
    }
}
