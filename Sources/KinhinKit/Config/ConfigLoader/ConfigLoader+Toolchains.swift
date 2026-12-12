import Foundation

extension ConfigLoader {
    // MARK: - Toolchains section

    /// Validates and resolves the `toolchain_cache:` section: non-negative
    /// limits, and `auto_prune: false` only alongside explicit limits.
    static func parseToolchainCache(_ cache: PartialConfig.PartialCachePolicy) throws
        -> KinhinConfig.ToolchainCacheConfig
    {
        if let auto = cache.autoPrune, auto == false, cache.maxAgeDays == nil, cache.maxGB == nil {
            throw ConfigError.invalid(
                "toolchain_cache: set auto_prune: false together with explicit max_age_days / max_gb values, or remove the section (the defaults are auto_prune: true, 30 days, 50 GB)"
            )
        }
        if let days = cache.maxAgeDays, days < 0 {
            throw ConfigError.invalid("toolchain_cache.max_age_days must be >= 0 (0 = no age limit)")
        }
        if let gb = cache.maxGB, gb < 0 {
            throw ConfigError.invalid("toolchain_cache.max_gb must be >= 0 (0 = no size limit)")
        }
        return KinhinConfig.ToolchainCacheConfig(
            autoPrune: cache.autoPrune, maxAgeDays: cache.maxAgeDays, maxGB: cache.maxGB)
    }

    /// Validates and resolves a toolchain set (`projects[].toolchains`).
    /// Beyond the usual
    /// shape checks (non-empty entries, no duplicates per list, non-negative
    /// cache values) this enforces the no-implicit-installs rule: a stack
    /// that needs a runtime (e.g. vercel → node) fails validation naming the
    /// fix, instead of silently installing the dependency.
    ///
    /// Public so the CLI can validate `image prepare --toolchain/--stack`
    /// flag overrides through the exact same rules as config parsing.
    public static func parseToolchains(
        _ partial: PartialConfig.PartialToolchains, requireChecksums: Bool = true
    ) throws -> KinhinConfig.ToolchainsConfig {
        if partial.cache != nil {
            throw ConfigError.invalid(
                "toolchains.cache is gone: the cache policy moved to toolchain_cache:. \(ConfigMigrator.hint)")
        }
        let specs = try Self.parseList(partial.specs, key: "toolchains.specs")
        let brew = try Self.parseList(partial.brew, key: "toolchains.brew")
        let stackNames = try Self.parseList(partial.stacks, key: "toolchains.stacks")
        // These reach bake scripts: shell metacharacters, spaces and a leading
        // `-` are rejected up front.
        try Self.requireSafeEntries(specs, key: "toolchains.specs")
        try Self.requireSafeEntries(brew, key: "toolchains.brew")
        try Self.requireSafeEntries(stackNames, key: "toolchains.stacks")

        let toolchains = KinhinConfig.ToolchainsConfig(
            specs: partial.specs != nil ? specs : nil,
            brew: partial.brew != nil ? brew : nil,
            stacks: partial.stacks != nil ? stackNames : nil
        )

        // Stack ids must be known, and their runtime prerequisites must be
        // explicitly selected. Unknown specs/brew entries stay legal (pass-
        // through); stacks are kinhin-curated so an unknown id is a typo.
        var resolvedStacks: [ToolchainStack] = []
        for name in stackNames {
            let (id, _) = ToolchainStack.splitSpec(name)
            guard let stack = ToolchainCatalog.stack(id: id) else {
                throw ConfigError.invalid(
                    "toolchains.stacks: unknown stack '\(id)' (known: \(ToolchainCatalog.stacks.map(\.id).joined(separator: ", ")))"
                )
            }
            resolvedStacks.append(stack)
        }

        // No implicit installs: each stack's runtime requirements must be
        // selected explicitly. `dotnet` in specs is the C#/.NET toolchain;
        // `node` covers every node-family entry.
        let specRoots = Set(specs.map { ToolchainCatalog.rootTool(of: $0) })
        for stack in resolvedStacks {
            for requirement in stack.requires {
                guard specRoots.contains(requirement.toolID) else {
                    throw ConfigError.invalid(
                        "toolchains: stack '\(stack.id)' requires \(requirement.rawValue) — add it to toolchains.specs (e.g. \"\(requirement.example)\")"
                    )
                }
            }
        }

        // Same no-implicit-installs rule for individual tools that need a
        // runtime (pnpm, yarn, playwright, cypress, netlify-cli, …).
        for spec in specs {
            let root = ToolchainCatalog.rootTool(of: spec)
            guard let tool = ToolchainCatalog.tool(id: root), !tool.requires.isEmpty else { continue }
            for requirement in tool.requires {
                guard specRoots.contains(requirement.toolID) else {
                    throw ConfigError.invalid(
                        "toolchains: '\(root)' requires \(requirement.rawValue) — add it to toolchains.specs (e.g. \"\(requirement.example)\")"
                    )
                }
            }
        }

        var result = toolchains
        result.releases = try parseReleases(partial.releases, specs: specs, requireChecksums: requireChecksums)
        return result
    }

    /// `toolchains:` on a bake target (`images:` entry, `container:`, a pool, `docker:`): nil when unset, errors
    /// prefixed with where they are.
    static func parseTargetToolchains(
        _ partial: PartialConfig.PartialToolchains?, key: String, platform: ToolchainPlatform
    ) throws -> KinhinConfig.ToolchainsConfig? {
        guard let partial else { return nil }
        do {
            let parsed = try parseToolchains(partial)
            try rejectIgnoredVersions(parsed.specs ?? [], platform: platform)
            return parsed
        } catch let error as ConfigError {
            guard case .invalid(let message) = error else { throw error }
            throw ConfigError.invalid("\(key): \(message)")
        }
    }

    /// An image must not be asked for a version it will not get: on `platform`, brew, apt and gem install whatever
    /// they carry. `latest` asks for exactly that. Only image targets refuse it; `projects:` and repo files accepted
    /// such pins before and still do.
    private static func rejectIgnoredVersions(_ specs: [String], platform: ToolchainPlatform) throws {
        for spec in specs {
            let (id, version) = ToolchainStack.splitSpec(spec)
            guard let version, version != ResolvedRelease.latest, let tool = ToolchainCatalog.tool(id: id),
                tool.platforms.contains(platform)
            else { continue }
            switch tool.installer(for: platform) {
            case .mise, .npm, .release: continue
            case .brew, .apt, .gem:
                let name = platform == .macOS ? "macOS" : "Linux"
                throw ConfigError.invalid(
                    "toolchains.specs: '\(spec)' names a version that \(id)'s \(name) installer ignores; write '\(id)'")
            }
        }
    }

    /// Rejects a hand-written label this target's baked toolchains already derive: spelling it out would drift from
    /// the version in `specs`.
    static func validateToolLabels(_ labels: [String]?, derived: [String], key: String) throws {
        let reserved = Set(derived.map { $0.lowercased() })
        for label in labels ?? [] where reserved.contains(label.lowercased()) {
            throw ConfigError.invalid(
                "\(key) must not include '\(label)': kinhin adds it from this target's toolchains")
        }
    }

    /// `toolchains.releases`, checked against the release-installed tools in `specs`. A version pinned in
    /// `config.yaml` needs its checksum (`requireChecksums`; a repo file cannot set one); `latest` cannot have one,
    /// since its asset changes with each release.
    private static func parseReleases(
        _ raw: [String: PartialConfig.PartialRelease]?, specs: [String], requireChecksums: Bool
    ) throws -> [String: KinhinConfig.ToolchainsConfig.ReleaseSettings]? {
        var versions: [String: String] = [:]
        for spec in specs {
            let (id, version) = ToolchainStack.splitSpec(spec)
            guard case .release = ToolchainCatalog.tool(id: id)?.installer else { continue }
            guard versions[id] == nil else {
                throw ConfigError.invalid("toolchains.specs names '\(id)' twice: an image holds one version of it")
            }
            versions[id] = version ?? ResolvedRelease.latest
        }

        var settings: [String: KinhinConfig.ToolchainsConfig.ReleaseSettings] = [:]
        for (id, entry) in (raw ?? [:]).sorted(by: { $0.key < $1.key }) {
            let key = "toolchains.releases.\(id)"
            guard versions[id] != nil else {
                throw ConfigError.invalid(
                    "\(key) has no matching release tool in toolchains.specs (add \"\(id)@<version>\" or remove it)")
            }
            let repository = entry.repository?.trimmingCharacters(in: .whitespaces)
            if let repository,
                repository.range(of: #"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z"#, options: .regularExpression) == nil
            {
                throw ConfigError.invalid("\(key).repository must be owner/name on GitHub, got '\(repository)'")
            }
            let base = entry.baseURL?.trimmingCharacters(in: .whitespaces)
            if let base, !base.lowercased().hasPrefix("https://") {
                throw ConfigError.invalid("\(key).base_url must be an https:// URL, got '\(base)'")
            }
            let checksum = entry.checksum?.trimmingCharacters(in: .whitespaces)
            if let checksum,
                checksum.range(of: #"^sha256:[0-9a-fA-F]{64}\z"#, options: .regularExpression) == nil
            {
                throw ConfigError.invalid(
                    "\(key).checksum must be sha256: followed by 64 hex characters, got '\(checksum)'")
            }
            settings[id] = .init(checksum: checksum, repository: repository, baseURL: base)
        }

        for (id, version) in versions.sorted(by: { $0.key < $1.key }) {
            let key = "toolchains.releases.\(id).checksum"
            if version == ResolvedRelease.latest {
                if settings[id]?.checksum != nil {
                    throw ConfigError.invalid(
                        "\(key) cannot be set with the latest release: its asset changes with each one. Pin a version "
                            + "to verify a checksum")
                }
                continue
            }
            guard
                version.range(of: #"^v?\d+\.\d+\.\d+([-.+][0-9A-Za-z.+-]+)?\z"#, options: .regularExpression) != nil
            else {
                throw ConfigError.invalid(
                    "toolchains.specs: '\(id)@\(version)' is not a release tag: name MAJOR.MINOR.PATCH "
                        + "(v1.2.3) or latest")
            }
            if requireChecksums, settings[id]?.checksum == nil {
                throw ConfigError.invalid(
                    "\(key) is required for a pinned version: download the asset and run `sha256sum <asset>`, or "
                        + "use \(id)@latest")
            }
        }
        return settings.isEmpty ? nil : settings
    }

    /// Shared list parsing: every entry non-empty, no duplicates, list must
    /// not be all-whitespace. Returns [] for an absent list. Entries come back trimmed of ASCII whitespace, so
    /// what is validated is what is stored (config, labels, install scripts); other Unicode whitespace
    /// (U+00A0, U+2028) is not trimmed and fails the allowlist in `requireSafeEntries`.
    static func parseList(_ raw: [String]?, key: String) throws -> [String] {
        guard let raw else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        for entry in raw {
            let trimmed = entry.trimmingCharacters(in: asciiWhitespace)
            guard !trimmed.isEmpty else {
                throw ConfigError.invalid("\(key) entries must not be empty")
            }
            guard seen.insert(trimmed).inserted else {
                throw ConfigError.invalid("\(key): duplicate entry '\(trimmed)'")
            }
            result.append(trimmed)
        }
        return result
    }

    private static let asciiWhitespace = CharacterSet(charactersIn: " \t\n\r")

    static func requireSafeEntries(_ entries: [String], key: String) throws {
        for entry in entries {
            guard isSafeToolchainEntry(entry) else {
                throw ConfigError.invalid(
                    "\(key): '\(entry)' contains characters that are not allowed (letters, digits and . _ + : / @ = ~ ^ * , - only; no leading '-')"
                )
            }
        }
    }

    /// Allowlist for toolchain entries (`node@22`, `ubi:owner/repo`, `npm:@scope/pkg`,
    /// `homebrew/cask/foo`). Everything else is refused rather than escaped.
    static func isSafeToolchainEntry(_ entry: String) -> Bool {
        entry.range(of: #"^[A-Za-z0-9_][A-Za-z0-9._+:/@=~^*,-]*\z"#, options: .regularExpression) != nil
    }
}
