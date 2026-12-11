import Foundation
import Yams

extension ConfigLoader {
    // MARK: - Projects section

    /// Validates the `projects:` section: unique `owner/name` or `owner/*`
    /// patterns, each toolchain scope run through the same rules as the
    /// global `toolchains:` section.
    static func parseProjects(_ partials: [PartialConfig.PartialProject]) throws -> [KinhinConfig.ProjectConfig] {
        var projects: [KinhinConfig.ProjectConfig] = []
        var seen: Set<String> = []
        for partial in partials {
            guard let pattern = partial.pattern, !pattern.isEmpty else {
                throw ConfigError.invalid("projects entries need a non-empty pattern")
            }
            let segments = pattern.split(separator: "/", omittingEmptySubsequences: false)
            guard segments.count == 2, segments.allSatisfy({ !$0.isEmpty }),
                !segments[0].contains("*"), segments[1] == "*" || !segments[1].contains("*"),
                !pattern.contains("@")
            else {
                throw ConfigError.invalid("projects pattern '\(pattern)' must be owner/name or owner/*")
            }
            guard seen.insert(pattern.lowercased()).inserted else {
                throw ConfigError.invalid("duplicate projects pattern '\(pattern)'")
            }
            let toolchains = try partial.toolchains.map { try Self.parseToolchains($0) }
            let isolation = try parseIsolation(partial.isolation, key: "projects '\(pattern)' isolation")
            projects.append(
                KinhinConfig.ProjectConfig(
                    pattern: pattern, repoFile: partial.repoFile ?? false, toolchains: toolchains,
                    shareCache: partial.shareCache == true ? true : nil, isolation: isolation))
        }
        return projects
    }
}

/// A repo's `.kinhin.yml`: the toolchains its jobs need, read at the job's
/// own ref. The file is untrusted input that decides what gets installed on
/// the host, so it is far stricter than `config.yaml`: only a `toolchains:`
/// section, only catalog tools and stacks, a size cap, no cache policy, and
/// no brew or free-form entries.
public enum ProjectFileLoader {
    /// The preferred location: one `.kinhin/` folder per repo for everything kinhin reads from it.
    public static let preferredFileName = ".kinhin/config.yml"
    /// The original location, still read when the preferred file is absent.
    public static let fileName = ".kinhin.yml"
    /// Where a forge client looks, in order; the first file that exists wins.
    public static let searchPaths = [preferredFileName, fileName]
    /// How the file is named in messages (it may be either of the two).
    static let label = ".kinhin config file"
    public static let maxBytes = 16 * 1024
    /// How much of the file a forge client reads before giving up: the cap plus slack, so a file just over
    /// `maxBytes` still reaches `parse` and gets its precise message, while a hostile or runaway answer
    /// (a repo can make this path any size, a server any body) is cut off long before it fills memory.
    static let fetchLimit = maxBytes + 1024
    /// What a file too large to read reports, the same error `parse` gives.
    static var tooLargeError: ConfigError {
        ConfigError.invalid("\(label) is larger than \(maxBytes / 1024) KB")
    }

    /// Nodes (aliases counted once per use) and nesting depth a repo file may have.
    static let maxNodes = 2000
    static let maxDepth = 16

    /// False when `node` has more than `budget` nodes in all, or nests deeper than `maxDepth`. Stops as soon as the
    /// budget is spent, so the check itself is bounded however large the aliases would expand.
    private static func fits(_ node: Node, depth: Int, budget: inout Int) -> Bool {
        budget -= 1
        guard budget >= 0, depth <= maxDepth else { return false }
        if let sequence = node.sequence {
            for child in sequence where !fits(child, depth: depth + 1, budget: &budget) { return false }
        } else if let mapping = node.mapping {
            for (key, value) in mapping {
                guard fits(key, depth: depth + 1, budget: &budget), fits(value, depth: depth + 1, budget: &budget)
                else { return false }
            }
        }
        return true
    }

    private static let allowedTopLevelKeys: Set<String> = ["toolchains"]
    private static let allowedToolchainKeys: Set<String> = ["specs", "stacks"]

    /// Parses a `.kinhin.yml`. Returns nil toolchains when the file declares
    /// none. Throws `ConfigError.invalid` with a user-readable reason.
    public static func parse(_ data: Data) throws -> KinhinConfig.ToolchainsConfig? {
        guard data.count <= maxBytes else {
            throw ConfigError.invalid("\(label) is larger than \(maxBytes / 1024) KB")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw ConfigError.invalid("\(label) is not valid UTF-8")
        }
        let root: Node?
        do {
            root = try Yams.compose(yaml: text)
        } catch {
            throw ConfigError.invalid("\(label) is not valid YAML: \(error.localizedDescription)")
        }
        guard let root else { return nil }  // empty file
        // A 16 KB file of nested anchors and aliases ("billion laughs") is a tree of billions of nodes once the
        // aliases resolve, and serializing it below would take minutes. A real file has a few dozen nodes.
        var budget = maxNodes
        guard fits(root, depth: 0, budget: &budget) else {
            throw ConfigError.invalid("\(label) is too deeply nested or has too many entries (aliases count each use)")
        }
        guard let mapping = root.mapping else {
            throw ConfigError.invalid("\(label) must be a mapping with a toolchains: section")
        }
        for key in mapping.keys {
            guard let name = key.string, allowedTopLevelKeys.contains(name) else {
                throw ConfigError.invalid(
                    "\(label): unsupported key '\(key.string ?? "?")' (only toolchains: is allowed)")
            }
        }
        guard let toolchainsNode = mapping["toolchains"] else { return nil }
        guard let toolchainsMap = toolchainsNode.mapping else {
            throw ConfigError.invalid("\(label): toolchains must be a mapping with specs: and/or stacks:")
        }
        for key in toolchainsMap.keys {
            guard let name = key.string, allowedToolchainKeys.contains(name) else {
                throw ConfigError.invalid(
                    "\(label): toolchains.\(key.string ?? "?") is not allowed in a repo file (only specs and stacks)"
                )
            }
        }
        let partial: PartialConfig.PartialToolchains
        do {
            partial = try YAMLDecoder().decode(
                PartialConfig.PartialToolchains.self, from: Yams.serialize(node: toolchainsNode))
        } catch {
            throw ConfigError.invalid("\(label): toolchains is malformed: \(error.localizedDescription)")
        }
        let toolchains = try ConfigLoader.parseToolchains(partial, requireChecksums: false)
        // Repo files may only name tools kinhin curates: free-form mise
        // backends (`ubi:`, `npm:`, `cargo:` …) would let a repo pull
        // arbitrary code into an image built on this Mac.
        for spec in toolchains.specs ?? [] {
            let root = ToolchainCatalog.rootTool(of: spec)
            guard ToolchainCatalog.tool(id: root) != nil else {
                throw ConfigError.invalid(
                    "\(label): '\(root)' is not in the kinhin toolchain catalog (run `kinhin toolchains` to list it)"
                )
            }
            // The version part is installed as `name@version` by npm, gem and brew installers, so a URL, alias
            // (`npm:`, `git+`), path or option there would pull code the catalog never named.
            if let at = spec.firstIndex(of: "@") {
                let version = String(spec[spec.index(after: at)...])
                guard version.range(of: #"^[A-Za-z0-9][A-Za-z0-9._+-]*\z"#, options: .regularExpression) != nil else {
                    throw ConfigError.invalid(
                        "\(label): '\(spec)' has a version that is not allowed in a repo file (letters, digits and . _ + - only)"
                    )
                }
            }
        }
        if (toolchains.specs ?? []).isEmpty && (toolchains.stacks ?? []).isEmpty { return nil }
        return toolchains
    }
}
