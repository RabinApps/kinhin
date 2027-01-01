import Foundation

/// Placement for general names. A job asking for `kinhin` (or `kinhin-linux`, `kinhin-large`, …) may run on any
/// target that registers that name and has room. A forge hands a job to any runner carrying its labels, so a target
/// registers a name only when it can serve every job that asks for it. Jobs asking for no general name are untouched.
enum Placement {
    static let baseName = "kinhin"

    enum OS: String, Sendable {
        case macOS = "macos"
        case linux
    }

    /// One place an instance can start.
    struct Target: Sendable, Equatable {
        var runtime: RuntimeID
        /// Named Tart image; nil = the base image, or not Tart.
        var image: String? = nil
        /// Named Apple container pool; nil = the unnamed pool, or not Apple container.
        var pool: String? = nil
        var os: OS
        var cpus: Int
        var memoryGB: Int
        /// nil = unknown, which meets no disk minimum.
        var diskGB: Int? = nil
        /// The labels a job rewritten to this target carries, so pool and image routing send it here.
        var routingLabels: [String]

        func meets(_ size: KinhinConfig.PlacementConfig.Size) -> Bool {
            guard cpus >= size.cpus, memoryGB >= size.memoryGB else { return false }
            guard let disk = size.diskGB else { return true }
            return (diskGB ?? 0) >= disk
        }

        /// The general names this target's runners register.
        func names(sizes: [String: KinhinConfig.PlacementConfig.Size]) -> [String] {
            let osName = "\(Placement.baseName)-\(os.rawValue)"
            var names = [Placement.baseName, osName]
            for (name, size) in sizes.sorted(by: { $0.key < $1.key }) where meets(size) {
                names += ["\(Placement.baseName)-\(name)", "\(osName)-\(name)"]
            }
            return names
        }
    }

    /// Every name `sizes` can produce, lowercased.
    static func allNames(sizes: [String: KinhinConfig.PlacementConfig.Size]) -> Set<String> {
        var names: Set<String> = []
        for prefix in [baseName, "\(baseName)-macos", "\(baseName)-linux"] {
            names.insert(prefix)
            for size in sizes.keys { names.insert("\(prefix)-\(size)") }
        }
        return names
    }

    /// The general names among `labels`, when they hold any (`kinhin` with an OS name beside it).
    static func generalNames(in labels: [String]) -> [String] {
        let lowered = labels.map { $0.lowercased() }
        guard lowered.contains(baseName),
            lowered.contains("\(baseName)-\(OS.linux.rawValue)") || lowered.contains("\(baseName)-\(OS.macOS.rawValue)")
        else { return [] }
        let markers = ["container", "docker", "host"]
        return lowered.filter { !JobResources.isSizeLabel($0) }.filter { label in
            label == baseName
                || label.hasPrefix("\(baseName)-")
                    && !markers.contains {
                        label == "\(baseName)-\($0)" || label.hasPrefix("\(baseName)-\($0)-")
                    }
        }
    }

    /// `targets` without those whose image is not built, which could not start a runner. A named Tart image is built
    /// only when listed, so a failed or empty listing leaves every named one out.
    static func built(_ targets: [Target], unbuiltPools: Set<String>, listedImages: Set<String>) -> [Target] {
        targets.filter { target in
            if let pool = target.pool, unbuiltPools.contains(pool) { return false }
            if let image = target.image { return listedImages.contains(image) }
            return true
        }
    }

    /// Smallest first, so big targets stay free; containers before VMs, so the two macOS VM slots stay free.
    static func preferred(_ targets: [Target]) -> [Target] {
        func rank(_ target: Target) -> (Int, Int, Int) {
            let runtime =
                switch target.runtime {
                case .appleContainer: 0
                case .docker: 1
                default: target.os == .linux ? 2 : 3
                }
            return (runtime, target.cpus, target.memoryGB)
        }
        return targets.enumerated().sorted { a, b in
            let (x, y) = (rank(a.element), rank(b.element))
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }

    /// Rewrites each job asking for general names to one target: its runtime hint and routing labels. `claim` is asked
    /// in job order and takes the slot it grants. A job whose eligible targets are all full goes to the most preferred
    /// one, so it still counts as demand and is placed again next pass. A job no target can serve is returned apart,
    /// so it never starts a runner that could not take it. `isStarted` takes the instance a target has for the job already,
    /// which comes before any room.
    static func resolve(
        _ jobs: [ForgeJob], targets: [Target], sizes: [String: KinhinConfig.PlacementConfig.Size],
        canServe: (Target, ForgeJob) -> Bool = { _, _ in true },
        isStarted: (Target, ForgeJob) -> Bool = { _, _ in false }, claim: (Target, ForgeJob) -> Bool
    ) -> (jobs: [ForgeJob], unplaceable: [ForgeJob]) {
        let general = allNames(sizes: sizes)
        let ordered = preferred(targets)
        var placed: [ForgeJob] = []
        var unplaceable: [ForgeJob] = []
        for job in jobs {
            let asked = Set((job.labels ?? []).map { $0.lowercased() }).intersection(general)
            guard !asked.isEmpty else {
                placed.append(job)
                continue
            }
            // The job's other labels (`self-hosted`, an architecture, a tool) must all be on the target's runners.
            let others = Set((job.labels ?? []).map { $0.lowercased() }).subtracting(general)
            let named = ordered.filter {
                asked.isSubset(of: Set($0.names(sizes: sizes)))
                    && others.isSubset(of: Set($0.routingLabels.map { $0.lowercased() }))
            }
            // With no target for its size it still goes to one, where the queue says why it cannot run.
            let able = named.filter { canServe($0, job) }
            let eligible = able.isEmpty ? named : able
            guard let first = eligible.first else {
                unplaceable.append(job)
                continue
            }
            let target = eligible.first { isStarted($0, job) } ?? eligible.first { claim($0, job) } ?? first
            placed.append(job.placed(runtime: target.runtime, labels: target.routingLabels))
        }
        return (placed, unplaceable)
    }
}

extension ForgeJob {
    func placed(runtime: RuntimeID, labels: [String]) -> ForgeJob {
        replacing(labels: labels, runtimeHint: runtime)
    }
}
