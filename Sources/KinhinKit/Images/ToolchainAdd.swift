import Foundation

/// `kinhin toolchains add`: puts tools in one image's `toolchains:` and installs them on the instances of it that
/// are running, without rebaking. The install runs as the guest's own user (the one the bake runs as), so Homebrew
/// works and runner users still cannot write it.
public struct ToolchainAdd: Sendable {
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
        return try YAMLText.editing(yaml) { plain in
            try paths.reduce(plain) { try ToolchainsConfigEditor.set(merged, at: $1, in: $0) }
        }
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
            if record.outsideRunner == true {
                skipped.append(Skipped(id: record.id, reason: "gets a new VM from the image for its next step"))
                continue
            }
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

    /// Adds the tools to the target's prepared image, without a bake.
    public typealias ImageUpdate = @Sendable (Target, KinhinConfig.ToolchainsConfig) async throws -> Void

    /// What happened to the prepared image.
    public enum ImageOutcome: Equatable, Sendable {
        case updated
        /// Its bake record already lists every tool.
        case alreadyThere
        case failed(String)
    }

    public struct Report: Sendable {
        public let target: Target
        /// The config gained something (false when every id was already listed).
        public let configChanged: Bool
        public let updated: [String]
        public let skipped: [Skipped]
        public let image: ImageOutcome

        public var isComplete: Bool {
            if case .failed = image { return false }
            return skipped.isEmpty
        }
    }

    let configURL: URL
    let exec: GuestExec
    let records: @Sendable () -> [VMRecord]
    let updateImage: ImageUpdate
    let bakedImages: @Sendable () -> BakedImageStore
    /// The host the config is judged on (tests name it).
    let host: HostFacts

    public init(
        configURL: URL = Paths.config, records: @escaping @Sendable () -> [VMRecord] = { FleetStore().all },
        bakedImages: @escaping @Sendable () -> BakedImageStore = { BakedImageStore() },
        updateImage: @escaping ImageUpdate, exec: @escaping GuestExec, host: HostFacts = .current()
    ) {
        self.host = host
        self.configURL = configURL
        self.records = records
        self.bakedImages = bakedImages
        self.updateImage = updateImage
        self.exec = exec
    }

    /// Writes the config first (a rejected edit installs nothing), installs on every running instance of the target,
    /// then adds the tools to its image. `progress` is told what starts.
    public func run(
        ids: [String], pool: String?, progress: @Sendable (String) -> Void = { _ in }
    ) async throws -> Report {
        let before = try ConfigFileEdit.read(configURL)
        let config = try ConfigLoader.parse(before, host: host)
        let target = try Self.target(named: pool, in: config)
        let plan = try Self.plan(adding: ids, to: target.existing, platform: target.platform)
        let after = try Self.updatedYAML(before, target: target, merged: plan.merged)
        if after != before {
            try ConfigFileEdit.apply(to: configURL, host: host) { _ in after }
        }

        let script = Self.installScript(requested: plan.requested, target: target)
        var found = Self.instances(of: target, records: records(), config: config)
        var results = await install(script, on: found.running, progress: progress)
        let image = await updateImage(target, adding: plan.requested, progress: progress)
        // Instances started while the image was being updated may have come from the old one.
        found = Self.instances(of: target, records: records(), config: config)
        let late = found.running.filter { results[$0.id] == nil }
        results.merge(await install(script, on: late, progress: progress)) { first, _ in first }

        let updated = results.filter { $0.value == nil }.map(\.key)
        let failed = results.compactMap { id, failure in failure.map { Skipped(id: id, reason: $0) } }
        return Report(
            target: target, configChanged: after != before, updated: updated.sorted(),
            skipped: (found.skipped.filter { results[$0.id] == nil } + failed).sorted { $0.id < $1.id }, image: image)
    }

    /// Runs `script` on each instance at once. The value is nil on success, else why it failed.
    private func install(
        _ script: String, on instances: [VMRecord], progress: @Sendable (String) -> Void
    ) async -> [String: String?] {
        let exec = self.exec
        return await withTaskGroup(of: (String, String?).self) { group in
            for record in instances {
                progress("installing on \(record.id)")
                group.addTask {
                    do {
                        let result = try await exec(record, script)
                        return (record.id, result.succeeded ? nil : LogRedactor.redact(result.failureExcerpt))
                    } catch {
                        return (record.id, LogRedactor.redact(error.localizedDescription))
                    }
                }
            }
            var results: [String: String?] = [:]
            for await (id, failure) in group { results.updateValue(failure, forKey: id) }
            return results
        }
    }

    private func updateImage(
        _ target: Target, adding requested: KinhinConfig.ToolchainsConfig, progress: @Sendable (String) -> Void
    ) async -> ImageOutcome {
        let store = bakedImages()
        let record = store.record(for: target.recordKey)
        let baked = record?.toolchains ?? []
        // Compare with the version each tool is at, not with every entry: a record written before entries were
        // replaced can list several versions of one tool, and the last one is the one the image runs.
        let latest = Self.latestByTool(baked)
        let missing = requested.entries.filter { latest[ToolchainStack.splitSpec($0).id] != $0 }
        guard !missing.isEmpty else { return .alreadyThere }
        progress("adding to \(target.title) (no rebake)")
        do {
            try await updateImage(target, requested)
        } catch {
            return .failed(LogRedactor.redact(error.localizedDescription))
        }
        store.recordToolchains(
            image: target.recordKey, source: record?.source ?? target.imageName,
            toolchains: Self.replacing(baked, with: missing))
        return .updated
    }

    /// The record after `added` went into the image: each added entry takes the place of the entry for the same tool,
    /// so the record lists what the image runs, not every version it was ever given.
    /// The entry each tool is at in a record: the last one listed, since records are written in the order versions
    /// were added.
    static func latestByTool(_ baked: [String]) -> [String: String] {
        var latest: [String: String] = [:]
        for entry in baked { latest[ToolchainStack.splitSpec(entry).id] = entry }
        return latest
    }

    static func replacing(_ baked: [String], with added: [String]) -> [String] {
        let ids = Set(added.map { ToolchainStack.splitSpec($0).id })
        return baked.filter { !ids.contains(ToolchainStack.splitSpec($0).id) } + added
    }
}

public enum ToolchainAddError: Error, Equatable, LocalizedError {
    case usage(String)
    /// A running instance kinhin cannot install on, and why.
    case unreachable(String)

    public var errorDescription: String? {
        switch self {
        case .usage(let message): return message
        case .unreachable(let why): return "\(why); it gets the tools when it is replaced from the updated image"
        }
    }
}
