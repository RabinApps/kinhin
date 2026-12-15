import Foundation

/// What `kinhin image list` shows: every image installed on this Mac for the
/// runtimes kinhin bakes for (tart VMs, apple container, Docker), annotated
/// with its role in the config, its size, who is using it, and the configured
/// images that are not built yet. `build` is the pure core (testable with
/// injected listings); `probe` gathers the real ones.
public struct ImageInventory: Sendable, Equatable, Codable {
    public enum Runtime: String, Codable, Sendable {
        case tart
        case container
        case docker
    }

    /// What the image is to kinhin. `base` and `named` come from the config
    /// (deleting them means re-baking), `derived` from the per-project image
    /// index, `local` is anything else the runtime holds.
    public enum Role: String, Codable, Sendable {
        case base
        case named
        case derived
        case local
    }

    public struct Entry: Sendable, Equatable, Codable {
        public let name: String
        public let runtime: Runtime
        public let role: Role
        /// false = the name comes from config or the derived-image index only:
        /// there is nothing on disk to delete yet.
        public let present: Bool
        /// A derived-image record whose tart image is gone — deleting it
        /// removes the stale index entry and nothing else.
        public let stale: Bool
        /// tart's `Source` column: what the entry was cloned from (tart only).
        public let source: String?
        public let sizeGB: Int?
        public let lastUsedAt: Date?
        /// What a derived image was baked with ("go@1.22.5, node@20").
        public let summary: String?
        /// Runner VM ids (tart) or container ids (Linux runtimes) using it.
        public let usedBy: [String]
        /// What the bake installed from `toolchains:` (`baked-images.json`).
        public let toolchains: [String]?
        /// The current kinhin build needs this image (the firewall images, Apple's init image): never swept.
        public let required: Bool
        /// Entries with the same key occupy the same disk space (tart tags linking to one `sha256:` directory).
        public let storageKey: String?

        public init(
            name: String, runtime: Runtime, role: Role, present: Bool, stale: Bool = false,
            source: String? = nil, sizeGB: Int? = nil, lastUsedAt: Date? = nil, summary: String? = nil,
            usedBy: [String] = [], toolchains: [String]? = nil, required: Bool = false, storageKey: String? = nil
        ) {
            self.required = required
            self.storageKey = storageKey
            self.toolchains = toolchains
            self.name = name
            self.runtime = runtime
            self.role = role
            self.present = present
            self.stale = stale
            self.source = source
            self.sizeGB = sizeGB
            self.lastUsedAt = lastUsedAt
            self.summary = summary
            self.usedBy = usedBy
        }
    }

    public struct Section: Sendable, Equatable, Codable {
        public let runtime: Runtime
        /// Why this runtime's images could not be listed; nil = they were.
        public let unavailable: String?
        /// Why the runtime's instances could not be listed, so no entry's
        /// `usedBy` can be trusted; nil = they were. Delete and prune never
        /// touch such a section's images: "nobody uses it" is unknown.
        public let usageUnknown: String?
        public let entries: [Entry]

        public init(runtime: Runtime, unavailable: String?, usageUnknown: String? = nil, entries: [Entry]) {
            self.runtime = runtime
            self.unavailable = unavailable
            self.usageUnknown = usageUnknown
            self.entries = entries
        }

        /// Whether every configured image of this runtime (each container pool's, with `container.pools:`) is local:
        /// some configured entry is present and none is missing. False when the images could not be listed.
        public var configuredImagesPresent: Bool {
            entries.contains { $0.role == .base && $0.present } && !entries.contains { $0.role == .base && !$0.present }
        }

        /// Total disk usage of this runtime's installed images, in GB — what
        /// makes bloat visible at a glance (`kinhin image list` prints it
        /// under the section title). nil when the runtime reported no sizes:
        /// then every row says "—" and a total would be a guess.
        public var totalGB: Int? {
            let sizes = entries.filter(\.present).compactMap(\.sizeGB)
            return sizes.isEmpty ? nil : sizes.reduce(0, +)
        }

        /// How many images are actually on disk (not configured-but-not-built).
        public var presentCount: Int { entries.filter(\.present).count }
    }

    /// One runtime's raw picture: what it lists, and why it could not list.
    public struct RuntimeImages: Sendable, Equatable {
        /// nil = the listing worked; a string = it did not, and says why.
        public let unavailable: String?
        public let names: [String]
        public let sizesGB: [String: Int]
        /// tart's `Source` column by name (tart listings only).
        public let sources: [String: String]
        /// Runner VM ids / container ids of this runtime.
        public let instances: [String]
        /// nil = `instances` is the real list; a string = listing them
        /// failed (and says why), so `instances` is empty but not "unused".
        public let usageUnknown: String?
        /// Image name (every form the listing may print) → ids of the containers running from it, whoever made them.
        public let imageUsers: [String: [String]]
        /// Images the current kinhin build depends on besides the config's own (Apple's init image, the firewall
        /// images at their current tags): never swept. `keepTagPrefixes` keeps every tag of a repository instead.
        public let keep: [String]
        public let keepTagPrefixes: [String]
        /// tart image name → what it shares storage with (the `sha256:` directory an OCI tag links to).
        public let storageKeys: [String: String]

        public init(
            unavailable: String? = nil, names: [String] = [], sizesGB: [String: Int] = [:],
            sources: [String: String] = [:], instances: [String] = [], usageUnknown: String? = nil,
            imageUsers: [String: [String]] = [:], keep: [String] = [], keepTagPrefixes: [String] = [],
            storageKeys: [String: String] = [:]
        ) {
            self.imageUsers = imageUsers
            self.keep = keep
            self.keepTagPrefixes = keepTagPrefixes
            self.storageKeys = storageKeys
            self.unavailable = unavailable
            self.names = names
            self.sizesGB = sizesGB
            self.sources = sources
            self.instances = instances
            self.usageUnknown = usageUnknown
        }

        /// The listing shape for tart's `list` output — name, source and
        /// size, everything the image rows reason over.
        public init(tartEntries: [TartVM], instances: [String] = [], storageKeys: [String: String] = [:]) {
            var sizes: [String: Int] = [:]
            var sources: [String: String] = [:]
            for vm in tartEntries {
                sources[vm.name] = vm.source
                // Allocated storage (sizeGB), falling back to the declared
                // capacity for a tart too old to report a size — virtual
                // capacity alone over-states freeable space.
                if let size = vm.sizeGB ?? vm.diskGB { sizes[vm.name] = size }
            }
            self.init(
                names: tartEntries.map(\.name), sizesGB: sizes, sources: sources, instances: instances,
                storageKeys: storageKeys)
        }
    }

    public let sections: [Section]

    /// Every entry, sections in runtime order (tart, container, docker).
    public var entries: [Entry] { sections.flatMap(\.entries) }

    /// The names of every installed image, for "did you mean" hints.
    public var presentNames: [String] { entries.filter(\.present).map(\.name) }

    public init(sections: [Section]) {
        self.sections = sections
    }

    // MARK: - Building

    /// The inventory from injected listings. `tart` is always required (its
    /// section carries the "tart is not installed" reason); the Linux
    /// runtimes are optional — nil omits the section entirely (the CLI passes
    /// one only when the runtime is installed or configured). `only` narrows
    /// the result to the named runtimes (nil = every section offered above),
    /// which is what `image list --runtime <name>` prints.
    public static func build(
        config: KinhinConfig, tart: RuntimeImages, container: RuntimeImages? = nil,
        docker: RuntimeImages? = nil, fleet: [VMRecord] = [], projectRecords: [ProjectImageRecord] = [],
        bakedImages: [BakedImageRecord] = [], only: Set<Runtime>? = nil
    ) -> ImageInventory {
        var sections: [Section] = []
        if requested(.tart, in: only) {
            sections.append(
                section(
                    .tart, config: config, images: tart, fleet: fleet, projectRecords: projectRecords,
                    bakedImages: bakedImages))
        }
        if let container, requested(.container, in: only) {
            sections.append(section(.container, config: config, images: container, bakedImages: bakedImages))
        }
        if let docker, requested(.docker, in: only) {
            sections.append(section(.docker, config: config, images: docker, bakedImages: bakedImages))
        }
        return ImageInventory(sections: sections)
    }

    /// One runtime's section from a listing the caller already holds — the
    /// piece the checklist's image rows, the doctor's runtime sections and
    /// `image list` all reason over, so "is this image here?" has exactly one
    /// implementation. `build` composes these sections.
    public static func section(
        _ runtime: Runtime, config: KinhinConfig, images: RuntimeImages,
        fleet: [VMRecord] = [], projectRecords: [ProjectImageRecord] = [], bakedImages: [BakedImageRecord] = []
    ) -> Section {
        switch runtime {
        case .tart:
            return tartSection(config, images, fleet: fleet, projectRecords: projectRecords, bakedImages: bakedImages)
        case .container:
            // With named pools, an image counts only with the tag its runners start, as the engine decides which pools
            // can run (`poolsMissingImage`); a single-image section keeps the looser rule it always had.
            let pooled = !(config.container?.pools.isEmpty ?? true)
            return ociSection(
                .container, images, wanted: config.container?.enabledPoolImages ?? [],
                configured: config.container?.poolImages ?? [], exactTag: pooled, bakedImages: bakedImages)
        case .docker:
            return ociSection(
                .docker, images, wanted: config.docker.map { [$0.image] } ?? [], bakedImages: bakedImages)
        }
    }

    static func requested(_ runtime: Runtime, in only: Set<Runtime>?) -> Bool {
        only?.contains(runtime) ?? true
    }

    // MARK: - Tart

    private static func tartSection(
        _ config: KinhinConfig, _ images: RuntimeImages, fleet: [VMRecord], projectRecords: [ProjectImageRecord],
        bakedImages: [BakedImageRecord]
    ) -> Section {
        let named = config.images.map(\.name)
        let known = Set([config.image] + named + projectRecords.map(\.name))
        let records = Dictionary(projectRecords.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let listed = Set(images.names)
        var entries: [Entry] = []

        for name in images.names.sorted() where !isRunnerVM(name, fleet: fleet, known: known) {
            let role: Role
            if name == config.image {
                role = .base
            } else if named.contains(name) {
                role = .named
            } else if records[name] != nil {
                role = .derived
            } else {
                role = .local
            }
            // Base-image clones carry no `image` on their record; every other
            // instance names the derived image it was cloned from.
            let usedBy = fleet.filter { $0.image == name || (role == .base && $0.image == nil) }.map(\.id).sorted()
            entries.append(
                Entry(
                    name: name, runtime: .tart, role: role, present: true,
                    source: images.sources[name], sizeGB: images.sizesGB[name],
                    lastUsedAt: records[name]?.lastUsedAt, summary: records[name]?.summary, usedBy: usedBy,
                    toolchains: bakedToolchains(bakedImages, runtime: .tart, name: name),
                    storageKey: images.storageKeys[name]))
        }

        // "Configured but not built" and stale index entries need to know
        // what is on disk, so they are only claimed when the listing worked.
        if images.unavailable == nil {
            let configured: [(String, Role)] = [(config.image, .base)] + named.map { ($0, Role.named) }
            for (name, role) in configured where !listed.contains(name) {
                entries.append(Entry(name: name, runtime: .tart, role: role, present: false))
            }
            for record in projectRecords where !listed.contains(record.name) {
                entries.append(
                    Entry(
                        name: record.name, runtime: .tart, role: .derived, present: false, stale: true,
                        lastUsedAt: record.lastUsedAt, summary: record.summary))
            }
        }
        return Section(runtime: .tart, unavailable: images.unavailable, entries: sorted(entries))
    }

    /// A `tart list` row that kinhin runs as an instance, not an image:
    /// a tracked runner VM, a leftover image-build scratch VM, or (when it is
    /// not a known image) anything else carrying the runner prefixes.
    private static func isRunnerVM(_ name: String, fleet: [VMRecord], known: Set<String>) -> Bool {
        if known.contains(name) { return false }
        if fleet.contains(where: { $0.id == name }) { return true }
        if name.hasPrefix(ImagePreparer.scratchPrefix) { return true }
        return InstanceNaming.isOurs(name)
    }

    // MARK: - Container / Docker

    /// `wanted` are the configured images (every container pool's, or the Docker image): each is a base entry,
    /// listed as missing when no local tag matches it, or with `exactTag` unless the tag a runner starts from is local
    /// (`ociUses`; another tag of it does not count).
    private static func ociSection(
        _ runtime: Runtime, _ images: RuntimeImages, wanted: [String], configured: [String] = [],
        exactTag: Bool = false, bakedImages: [BakedImageRecord] = []
    ) -> Section {
        // `wanted` is what must be present (the enabled pools' images); `configured` adds the images of switched-off
        // pools, which are still the config's own: they keep their role and the in-use refusal, and are never reported missing.
        let known = wanted + configured
        var entries: [Entry] = []
        let listed = Set(images.names.filter { !$0.isEmpty && !$0.contains("<none>") })
        for name in listed.sorted() {
            let matches = known.contains { ociMatches(name: name, wanted: $0) }
            let uses = known.contains { ociMatches(name: name, wanted: $0) && ociUses(name: name, wanted: $0) }
            let users = Set((uses ? images.instances : []) + (images.imageUsers[name] ?? []))
            let required =
                images.keep.contains { LinuxContainerCLI.referenceForms($0).contains(name) }
                || images.keepTagPrefixes.contains { name.hasPrefix($0) }
            entries.append(
                Entry(
                    name: name, runtime: runtime, role: matches ? .base : .local, present: true,
                    sizeGB: images.sizesGB[name], usedBy: users.sorted(),
                    toolchains: bakedToolchains(bakedImages, runtime: runtime, name: name), required: required))
        }
        func present(_ image: String) -> Bool {
            listed.contains { exactTag ? ociUses(name: $0, wanted: image) : ociMatches(name: $0, wanted: image) }
        }
        for image in wanted where images.unavailable == nil && !present(image) {
            entries.append(Entry(name: image, runtime: runtime, role: .base, present: false))
        }
        return Section(
            runtime: runtime, unavailable: images.unavailable, usageUnknown: images.usageUnknown,
            entries: sorted(entries))
    }

    /// base, named, derived, local — then alphabetical, so the listing (and
    /// its JSON form) is stable across runs.
    private static func sorted(_ entries: [Entry]) -> [Entry] {
        entries.sorted { lhs, rhs in
            if lhs.role != rhs.role { return roleRank(lhs.role) < roleRank(rhs.role) }
            return lhs.name < rhs.name
        }
    }

    private static func roleRank(_ role: Role) -> Int {
        switch role {
        case .base: return 0
        case .named: return 1
        case .derived: return 2
        case .local: return 3
        }
    }
}
