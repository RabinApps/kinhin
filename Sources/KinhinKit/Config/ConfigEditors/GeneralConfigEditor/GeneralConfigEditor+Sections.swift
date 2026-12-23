import Foundation
import Yams

// MARK: - Section toggles (container / docker)

extension GeneralConfigEditor {
    /// Remove or (re)write a whole top-level section block. `newText` renders
    /// the section when present.
    static func replaceSectionToggle(_ name: String, present: Bool, in yaml: String, newText: () -> String?) throws
        -> String
    {
        let root: Node?
        do {
            root = try Yams.compose(yaml: yaml)
        } catch {
            throw ConfigEditError.yamlParse(error.localizedDescription)
        }
        guard let root, root.mapping != nil else {
            throw ConfigEditError.yamlParse("top level must be a mapping")
        }
        var lines = yaml.components(separatedBy: "\n")

        let isTopKey = YAMLText.isTopLevelKey

        if let start = lines.firstIndex(where: { YAMLText.isSectionHeader($0, name) }) {
            var end = lines.count
            for index in (start + 1)..<lines.count where isTopKey(lines[index]) {
                end = index
                break
            }
            if present {
                var block = (newText() ?? "").components(separatedBy: "\n")
                block[0] = lines[start]  // keeps a comment on the header line
                lines.replaceSubrange(start..<end, with: block)
            } else {
                lines.replaceSubrange(start..<end, with: [])
            }
            return lines.joined(separator: "\n")
        }
        guard present, let block = newText() else { return lines.joined(separator: "\n") }
        YAMLText.trimTrailingBlankLines(&lines)
        lines.append(contentsOf: block.components(separatedBy: "\n"))
        return lines.joined(separator: "\n")
    }

    static func sectionText(_ c: Snapshot.Container) -> String {
        var lines = ["container:"]
        if !c.enabled { lines.append("  enabled: false") }
        if !c.image.isEmpty || c.pools.isEmpty { lines.append("  image: \(YAMLText.quoted(c.image))") }
        if let base = c.baseImage, !base.isEmpty { lines.append("  base_image: \(YAMLText.quoted(base))") }
        lines += ["  cpus: \(c.cpus)", "  memory_gb: \(c.memoryGB)"]
        if let labels = c.labels { lines.append("  labels: [\(labels.map(YAMLText.quoted).joined(separator: ", "))]") }
        if let fleetLabels = c.fleetLabels { lines.append("  fleet_labels: \(fleetLabels)") }
        if c.minIdle > 0 { lines.append("  min_idle: \(c.minIdle)") }
        if c.docker {
            let value = dockerValue(
                cache: c.dockerCache, buildCache: c.dockerBuildCache, buildCacheGB: c.dockerBuildCacheGB)
            lines.append("  docker: \(value)")
        }
        if !c.flags.isEmpty { lines.append("  flags: [\(c.flags.map(YAMLText.quoted).joined(separator: ", "))]") }
        if let platform = c.platform, !platform.isEmpty { lines.append("  platform: \(YAMLText.quoted(platform))") }
        if let diskGB = c.diskGB { lines.append("  disk_gb: \(diskGB)") }
        if let ttl = c.registryCacheTTLHours { lines.append("  registry_cache_ttl_hours: \(ttl)") }
        if let script = c.provisionScript { lines.append("  provision_script: \(YAMLText.quoted(script))") }
        if let toolchains = c.toolchains { lines += toolchains.yamlLines(indent: "  ") }
        if !c.pools.isEmpty {
            lines.append("  pools:")
            lines += c.pools.flatMap { $0.lines(indent: "    ") }
        }
        return lines.joined(separator: "\n")
    }

    /// `docker:` with Docker on, as the file writes it: `true`, or a mapping naming the options that differ from their
    /// defaults (`{ cache: false }`, `{ build_cache: true }`, or both).
    static func dockerValue(cache: Bool, buildCache: Bool = false, buildCacheGB: Int? = nil) -> String {
        let options =
            (cache ? [] : ["cache: false"]) + (buildCache ? ["build_cache: true"] : [])
            + (buildCacheGB.map { ["build_cache_gb: \($0)"] } ?? [])
        return options.isEmpty ? "true" : "{ \(options.joined(separator: ", ")) }"
    }

    static func sectionText(_ d: Snapshot.Docker) -> String {
        var lines = ["docker:"]
        if !d.enabled { lines.append("  enabled: false") }
        lines.append("  image: \(YAMLText.quoted(d.image))")
        if let base = d.baseImage, !base.isEmpty { lines.append("  base_image: \(YAMLText.quoted(base))") }
        lines += ["  cpus: \(d.cpus)", "  memory_gb: \(d.memoryGB)", "  max_slots: \(d.maxSlots)"]
        if let platform = d.platform, !platform.isEmpty { lines.append("  platform: \(YAMLText.quoted(platform))") }
        if let fleetLabels = d.fleetLabels { lines.append("  fleet_labels: \(fleetLabels)") }
        if d.minIdle > 0 { lines.append("  min_idle: \(d.minIdle)") }
        if let diskGB = d.diskGB { lines.append("  disk_gb: \(diskGB)") }
        if let script = d.provisionScript { lines.append("  provision_script: \(YAMLText.quoted(script))") }
        if let toolchains = d.toolchains { lines += toolchains.yamlLines(indent: "  ") }
        if let sandbox = d.runtimeSandbox { lines.append("  runtime_sandbox: \(sandbox.rawValue)") }
        return lines.joined(separator: "\n")
    }
}
