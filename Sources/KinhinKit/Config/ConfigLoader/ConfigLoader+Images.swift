import Foundation

// MARK: - Section validators (base_image, images)

extension ConfigLoader {
    /// `base_image:` is optional; when present it must be usable as a bare
    /// image reference (see `LinuxBaseImage.problem(with:)`).
    static func validatedBaseImage(_ value: String?, key: String) throws -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if let problem = LinuxBaseImage.problem(with: trimmed) {
            throw ConfigError.invalid("\(key) \(problem) (an image like ubuntu:24.04 or debian:12)")
        }
        return trimmed
    }

    /// Validates the `images:` list: unique, safe names distinct from `image:`.
    /// Names starting with `kinhin-` or `orchard-` are rejected because fleet
    /// recovery and `kinhin cleanup` treat such VMs as runners and delete them.
    /// `primaryIsDefault`: the file leaves `image:` out, so `primary` is `KinhinConfig.default.image`; a clash with it
    /// says so, since the file never names it.
    static func parseImages(
        _ entries: [PartialConfig.PartialImage], primary: String, primaryIsDefault: Bool = false,
        fleetLabels: [String]
    ) throws -> [KinhinConfig.ImageConfig] {
        // Each name taken so far, and where: nil for `image:`, the index for an `images:` entry.
        var seen: [String: Int?] = [primary: nil]
        // The labels the runners actually advertise, derived ones included: entries may share written labels when
        // their toolchains tell them apart, and may not when the advertised sets are equal.
        var seenEffectiveLabelSets: Set<Set<String>> = []
        let fleet = Set(fleetLabels.map { $0.lowercased() })
        var result: [KinhinConfig.ImageConfig] = []
        for (index, entry) in entries.enumerated() {
            let position = "images[\(index)]"
            guard let name = entry.name, !name.isEmpty else {
                throw ConfigError.invalid("\(position).name is required")
            }
            guard name.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,63}\\z", options: .regularExpression) != nil else {
                throw ConfigError.invalid(
                    "\(position).name '\(name)' is not valid. Use letters, numbers, '.', '_' or '-', starting with a letter or number"
                )
            }
            guard !InstanceNaming.isOurs(name) else {
                throw ConfigError.invalid(
                    "\(position).name '\(name)' must not start with 'kinhin-' or 'orchard-': those names are reserved for runner VMs"
                )
            }
            if let owner = seen[name] {
                throw ConfigError.invalid(
                    Self.duplicateImageNameMessage(
                        name: name, index: index, earlier: owner, primaryIsDefault: primaryIsDefault))
            }
            seen[name] = index
            if let base = entry.baseImage, let problem = TartBaseImage.problem(with: base) {
                throw ConfigError.invalid("\(position).base_image \(problem)")
            }
            if let labels = entry.labels, labels.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                throw ConfigError.invalid("\(position).labels must not contain empty labels")
            }
            if let base = entry.baseImage, let labels = entry.labels,
                TartBaseImage.isLinux(base), labels.contains(where: { $0.lowercased() == "macos" })
            {
                throw ConfigError.invalid(
                    "\(position).labels must not include 'macos' on a Linux base_image: its "
                        + "runners cannot advertise macOS-only labels, so a job asking for them could never land on it")
            }
            let toolchains = try parseTargetToolchains(
                entry.toolchains, key: "\(position).toolchains",
                platform: entry.baseImage.map(TartBaseImage.isLinux) == true ? .linux : .macOS)
            // The model keeps the labels as written: its runners' advertised ones are derived from `toolchains`.
            let image = KinhinConfig.ImageConfig(
                name: name, baseImage: entry.baseImage, labels: entry.labels, toolchains: toolchains)
            try validateToolLabels(entry.labels, derived: image.toolLabels, key: "\(position).labels")
            let effective = image.advertisedLabels ?? []
            if !effective.isEmpty {
                guard seenEffectiveLabelSets.insert(Set(effective.map { $0.lowercased() })).inserted else {
                    throw ConfigError.invalid(
                        "\(position).labels duplicate another image's labels, so jobs could not tell them apart")
                }
            }
            if capturesFleetJobs(written: entry.labels ?? [], derived: image.toolLabels, fleet: fleet) {
                throw ConfigError.invalid(
                    "\(position).labels must include a label that is not already in the fleet labels: (and, with no "
                        + "labels, its toolchains must derive none of them), or every job would match this image")
            }
            let warm = entry.warmPool ?? 0
            if warm < 0 { throw ConfigError.invalid("\(position).warm_pool must be >= 0") }
            let minIdle = entry.minIdle ?? 0
            if minIdle < 0 { throw ConfigError.invalid("\(position).min_idle must be >= 0") }
            let update = try entry.update.map { try parseImageUpdateMode($0, key: "\(position).update") }
            let script = try validatedProvisionScript(entry.provisionScript, key: "\(position).provision_script")
            result.append(
                .init(
                    name: name, baseImage: entry.baseImage, labels: entry.labels, warmPool: warm, minIdle: minIdle,
                    update: update, toolchains: toolchains, provisionScript: script))
        }
        return result
    }

    /// Whether a job naming only fleet labels could select this target. Routing (`LabelMatch`) requires every written
    /// label, so with some written they must reach past the fleet's. With none, any one derived label selects it.
    static func capturesFleetJobs(written: [String], derived: [String], fleet: Set<String>) -> Bool {
        if written.isEmpty { return derived.contains { fleet.contains($0.lowercased()) } }
        return written.allSatisfy { fleet.contains($0.lowercased()) }
    }

    /// The error for `images[index].name` reusing a name: which key already has it, and how to fix it. `earlier` is
    /// the index of the `images:` entry that has it, or nil when it is `image:` (left out of the file when
    /// `primaryIsDefault`, so the default name is spelled out).
    static func duplicateImageNameMessage(name: String, index: Int, earlier: Int?, primaryIsDefault: Bool) -> String {
        let position = "images[\(index)].name"
        if let earlier {
            return "\(position) '\(name)' is already used by images[\(earlier)].name. Each images: entry needs its own "
                + "name: rename one of them"
        }
        if primaryIsDefault {
            return "\(position) '\(name)' clashes with image:, which is not set and so defaults to '\(name)'. "
                + "Rename this images: entry, or set image: to the name of the macOS image you prepared"
        }
        return "\(position) '\(name)' is the same as image: '\(name)'. image: is the default macOS image and "
            + "images: are extra ones, so each needs its own name: rename this images: entry, or change image:"
    }

    /// Labels for the default `image:` (`image_labels:`). Same rules as an `images:` entry's
    /// labels: no empty values, at least one label outside the fleet labels (or every job
    /// requesting the fleet labels would match the default image specifically), and no label
    /// set shared with a named `images:` entry (jobs could not tell them apart). A Linux
    /// default base additionally rejects `macos`: its runners never advertise macOS-only
    /// labels, so a job asking for the image's `macos` label could never land on it.
    static func validatedImageLabels(
        _ labels: [String], fleetLabels: [String], images: [KinhinConfig.ImageConfig], linuxBase: Bool
    ) throws -> [String] {
        if labels.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            throw ConfigError.invalid("image_labels must not contain empty labels")
        }
        if linuxBase, labels.contains(where: { $0.lowercased() == "macos" }) {
            throw ConfigError.invalid(
                "image_labels must not include 'macos' when base_image is a Linux image: its runners "
                    + "cannot advertise macOS-only labels, so a job asking for them could never land on it")
        }
        return labels
    }

    /// The default image's advertised labels must stay usable: not wholly inside the fleet labels (every job would
    /// match it) and different from every named image's (a job could not tell the two apart). Both sides include the
    /// labels of what they bake, so a `toolchains:` alone gives the default image a voice even when the file
    /// writes no `image_labels:`.
    static func validateDefaultImageLabelsDistinct(
        _ advertised: [String]?, written: [String], images: [KinhinConfig.ImageConfig], fleetLabels: [String]
    ) throws {
        guard let defaultLabels = advertised else { return }
        let own = Set(defaultLabels.map { $0.lowercased() })
        guard !own.isEmpty else { return }
        // With nothing written, everything advertised is derived.
        let fleet = Set(fleetLabels.map { $0.lowercased() })
        guard !capturesFleetJobs(written: written, derived: written.isEmpty ? defaultLabels : [], fleet: fleet) else {
            throw ConfigError.invalid(
                "image_labels must include a label that is not already in the fleet labels:, or every job would match the default image"
            )
        }
        for image in images {
            guard let imageLabels = image.advertisedLabels, !imageLabels.isEmpty else { continue }
            if Set(imageLabels.map { $0.lowercased() }) == own {
                throw ConfigError.invalid(
                    "image_labels duplicate the labels of images: \(image.name), so jobs could not tell them apart")
            }
        }
    }
}
