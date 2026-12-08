import Foundation

/// Which named `container.pools:` entry serves a job the runtime router sent to Apple container, and the labels each
/// pool's runners register with. The rule is the one named Tart `images:` follow (`ImageRouting`), plus explicit
/// targeting:
///
/// 1. A job that carries a pool's own marker (`runs-on: [..., kinhin-container-big]`) runs there.
/// 2. Else, among the pools of the architecture the job asks for (`x64` or `arm64` in its labels; every pool when it
///    names neither), the most specific one whose labels the job carries all of (case-insensitive, as the forges
///    compare them): the most labels wins, then the first by name.
/// 3. Else the default pool (`ContainerConfig.defaultPool`: among the pools that take jobs, the one marked
///    `default: true`, else the fewest labels, then the first by name), or, when that one runs the other architecture,
///    the same choice among the pools of the job's.
///    names neither), the most specific match by `LabelMatch`: the job carries all the pool's own labels, and the
///    pool bakes every tool label it asks for. The most matched labels wins, then the first by name.
/// 3. Else the default pool (`ContainerConfig.defaultPool`: the fewest labels, then the first by name), or, when that
///    one runs the other architecture, the same choice among the pools of the job's.

///
/// Empty for a section without `pools:`: its one pool keeps exactly the labels and routing it had before pools.
struct ContainerPoolRouting: Sendable, Equatable {
    /// One named pool as routing sees it.
    struct Entry: Sendable, Equatable {
        let name: String
        /// The pool's own `labels:`, as the file spells them: what a job must carry for rule 2.
        let ownLabels: [String]
        /// The labels the pool's toolchains derive; empty without any (see `LabelMatch`).
        let toolLabels: [String]
        /// Every label the pool's runners register with: the base labels (`RuntimePool.labelsFor`, honouring the
        /// pool's `fleet_labels` and swapping `arm64` for `x64` on an amd64 pool), its own, `kinhin-container` and
        /// `kinhin-container-<name>`, in that order.
        let labels: [String]
        /// The architecture the pool's runners run.
        let platform: LinuxPlatform

        /// The label that targets this pool alone (rule 1).
        var marker: String { KinhinConfig.ContainerConfig.Pool.marker(forName: name) }
    }

    /// The named pools, sorted by name; empty without `pools:`.
    let entries: [Entry]
    /// The default pool's name ("" when `entries` is empty): among the pools that take jobs, the one marked
    /// `default: true`, else the fewest labels, then the first by name.
    let defaultName: String

    static let none = ContainerPoolRouting(entries: [], defaultName: "")

    private init(entries: [Entry], defaultName: String) {
        self.entries = entries
        self.defaultName = defaultName
    }

    /// The table for `pools` (a section's named pools; none for a section without `pools:`) on a fleet labelled
    /// `fleetLabels`. `honoursFleetLabels` is false on a fleet without a `runtimes:` section, whose one runtime
    /// always registers with the fleet labels (`fleet_labels:` only splits pools of a mixed fleet), as before pools.
    init(pools: [KinhinConfig.ContainerConfig.Pool], fleetLabels: [String], honoursFleetLabels: Bool = true) {
        let named = pools.filter(\.isNamed).sorted { $0.name < $1.name }
        self.entries = named.map { pool in
            var labels = RuntimePool.labelsFor(
                .appleContainer, fleetLabels: fleetLabels, containerExtra: pool.advertisedLabels,
                containerPlatform: pool.platform,
                inheritingFleetLabels: honoursFleetLabels ? pool.fleetLabels ?? true : true)
            if let marker = pool.marker, !labels.contains(marker) { labels.append(marker) }
            return Entry(
                name: pool.name, ownLabels: pool.labels ?? [], toolLabels: pool.toolLabels,
                labels: labels, platform: pool.platform)
        }
        self.defaultName = KinhinConfig.ContainerConfig.defaultPool(of: named)?.name ?? ""
    }

    var isEmpty: Bool { entries.isEmpty }

    /// The pool `name` resolves to: that pool, else the default one (a record without a pool, or from a pool since
    /// removed). Nil only when the table is empty.
    func entry(named name: String?) -> Entry? {
        entries.first { $0.name == name } ?? entries.first { $0.name == defaultName }
    }

    /// The pool a job targets by its marker (rule 1), if any.
    func explicitPool(for jobLabels: [String]?) -> Entry? {
        let requested = Set((jobLabels ?? []).map { $0.lowercased() })
        return entries.first { requested.contains($0.marker) }
    }

    /// The pool that serves a job with `jobLabels` (rules 1 to 3). Nil when the table is empty, or when the job asks
    /// for tool labels no single pool carries: counting it against a pool would start runners that cannot take it.
    func pool(for jobLabels: [String]?) -> Entry? {
        if let explicit = explicitPool(for: jobLabels) { return explicit }
        let requested = Set((jobLabels ?? []).map { $0.lowercased() })
        let wanted = Self.requestedPlatform(requested)
        let candidates = entries.filter { wanted == nil || $0.platform == wanted }
        let targets = candidates.map { LabelMatch.Target(own: $0.ownLabels, derived: $0.toolLabels) }
        // Every pool's tool labels constrain the job, including those only another architecture bakes.
        let tools = entries.flatMap(\.toolLabels)
        if let index = LabelMatch.best(of: targets, requested: requested, known: tools) { return candidates[index] }
        let asked = requested.intersection(tools.map { $0.lowercased() })
        if !asked.isEmpty {
            // The fallbacks below ignore labels, so a tool constraint narrows them first.
            let able = candidates.filter { asked.isSubset(of: ($0.ownLabels + $0.toolLabels).map { $0.lowercased() }) }
            return able.first { $0.name == defaultName } ?? able.min { $0.name < $1.name }
        }
        if let fallback = candidates.first(where: { $0.name == defaultName }) { return fallback }
        let ofJobsPlatform = candidates.min { ($0.ownLabels.count, $0.name) < ($1.ownLabels.count, $1.name) }
        return ofJobsPlatform ?? entry(named: defaultName)
    }

    /// The architecture a job asks for by label: `x64` or `arm64` (lowercased `labels`), nil when it names neither or
    /// both (no runner carries both, so neither narrows the choice).
    static func requestedPlatform(_ labels: Set<String>) -> LinuxPlatform? {
        let x64 = labels.contains(LinuxPlatform.amd64.runnerLabel)
        let arm64 = labels.contains(LinuxPlatform.arm64.runnerLabel)
        if x64 == arm64 { return nil }
        return x64 ? .amd64 : .arm64
    }
}
