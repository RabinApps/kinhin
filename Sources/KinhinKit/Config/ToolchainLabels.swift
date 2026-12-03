import Foundation

// MARK: - Runner labels derived from what a target bakes

extension KinhinConfig.ToolchainsConfig {
    /// The `runs-on:` labels a target baking this set advertises: for every catalog tool or stack written with an
    /// `@version` and installed on `platform`, its id and `<id>-<version>` (`go`, `go-1-23-4`). Bare entries, `brew`
    /// and pass-through specs add none.
    public func runnerLabels(platform: ToolchainPlatform) -> [String] {
        var out: [String] = []
        // mise makes the first listed version of a tool the unversioned command, so only that entry names a version.
        var listed: Set<String> = []
        func add(_ entry: String, _ platforms: (String) -> [ToolchainPlatform]?) {
            let (id, version) = ToolchainStack.splitSpec(entry.trimmingCharacters(in: .whitespacesAndNewlines))
            guard listed.insert(id).inserted, let version, platforms(id)?.contains(platform) == true else { return }
            for label in [id, id + "-" + Self.labelComponent(version)] where !out.contains(label) {
                out.append(label)
            }
        }
        // Only an installer that honors the version earns a label: brew, apt and gem install whatever they carry.
        for spec in specs ?? [] {
            add(spec) { id in
                guard let tool = ToolchainCatalog.tool(id: id) else { return nil }
                switch tool.installer(for: platform) {
                case .mise, .npm, .release: return tool.platforms
                case .brew, .apt, .gem: return nil
                }
            }
        }
        for stack in stacks ?? [] {
            add(stack) { id in
                ToolchainCatalog.stack(id: id).flatMap { $0.versionKind == nil ? nil : $0.platforms }
            }
        }
        return out
    }

    /// A version as a label component: `v1.2.3` → `v1-2-3`, `temurin-21` → `temurin-21`.
    static func labelComponent(_ version: String) -> String {
        var out = ""
        for character in version.lowercased() {
            if character.isLetter || character.isNumber {
                out.append(character)
            } else if !out.hasSuffix("-") {
                out.append("-")
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        return out
    }

    /// `labels` plus this set's, each once: what a target that bakes it registers its runners with. The model stores
    /// only the labels the file spells, so an editor writing it back cannot bake a derived label into the file.
    static func advertising(
        _ toolchains: Self?, on platform: ToolchainPlatform, _ labels: [String]?
    ) -> [String]? {
        let derived = toolchains?.runnerLabels(platform: platform) ?? []
        guard !derived.isEmpty else { return labels }
        var out = labels ?? []
        for label in derived where !out.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
            out.append(label)
        }
        return out
    }

    /// Every spec and stack as written, for logs and the baked-image record.
    var entries: [String] { (specs ?? []) + (brew ?? []).map { "brew:\($0)" } + (stacks ?? []) }

    /// Whether any entry follows upstream instead of naming a version.
    var hasUnpinnedEntry: Bool {
        ((specs ?? []) + (stacks ?? [])).contains {
            let version = ToolchainStack.splitSpec($0).version
            return version == nil || version == ResolvedRelease.latest
        } || !(brew ?? []).isEmpty
    }
}

// MARK: - Carried through the config editors

extension KinhinConfig.ToolchainsConfig {
    /// The block as written, for the editors that rewrite a section: nil when the file has none.
    init?(raw: PartialConfig.PartialToolchains?) {
        guard let raw else { return nil }
        self.init(
            specs: raw.specs, brew: raw.brew, stacks: raw.stacks,
            releases: raw.releases?.mapValues {
                ReleaseSettings(checksum: $0.checksum, repository: $0.repository, baseURL: $0.baseURL)
            })
    }

    /// `toolchains:` as block YAML at `indent`: the key, then every value that is set two spaces deeper.
    func yamlLines(indent: String) -> [String] {
        let inner = indent + "  "
        func list(_ values: [String]) -> String { "[\(values.map(YAMLText.quoted).joined(separator: ", "))]" }
        var body: [String] = []
        if let specs { body.append("\(inner)specs: \(list(specs))") }
        if let brew { body.append("\(inner)brew: \(list(brew))") }
        if let stacks { body.append("\(inner)stacks: \(list(stacks))") }
        if let releases, !releases.isEmpty {
            body.append("\(inner)releases:")
            for (id, settings) in releases.sorted(by: { $0.key < $1.key }) {
                var values: [String] = []
                if let checksum = settings.checksum { values.append("checksum: \(YAMLText.quoted(checksum))") }
                if let repository = settings.repository { values.append("repository: \(YAMLText.quoted(repository))") }
                if let base = settings.baseURL { values.append("base_url: \(YAMLText.quoted(base))") }
                body.append("\(inner)  \(YAMLText.quoted(id)): {\(values.joined(separator: ", "))}")
            }
        }
        return body.isEmpty ? ["\(indent)toolchains: {}"] : ["\(indent)toolchains:"] + body
    }
}
