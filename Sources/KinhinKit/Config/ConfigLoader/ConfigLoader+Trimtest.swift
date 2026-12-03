import Foundation

// MARK: - trimtest: the release baked into runner images

extension ConfigLoader {
    /// `trimtest:` at `key`: nil when unset, an error when it names no release or an impossible combination.
    ///
    /// `auto_update: true` is the original spelling of `version: latest`; the two say the same thing (follow the newest
    /// release instead of naming one), so a file may use either but not both with a pinned version.
    static func parseTrimtest(
        _ raw: PartialConfig.PartialTrimtest?, key: String
    ) throws -> KinhinConfig.TrimtestConfig? {
        guard let raw else { return nil }
        var version = raw.version?.trimmingCharacters(in: .whitespaces)
        if version?.isEmpty == true { version = nil }

        if raw.autoUpdate == true {
            if let version, version != KinhinConfig.TrimtestConfig.latest {
                throw ConfigError.invalid(
                    "\(key).auto_update is true but version is '\(version)': a pinned version never updates. "
                        + "Use version: latest, or drop auto_update")
            }
            version = KinhinConfig.TrimtestConfig.latest
        } else if raw.autoUpdate == false, version == KinhinConfig.TrimtestConfig.latest {
            throw ConfigError.invalid(
                "\(key).version is 'latest', which always follows releases: remove auto_update: false, or pin a "
                    + "version")
        }
        guard let version else {
            throw ConfigError.invalid(
                "\(key).version is required: the release to bake (for example \"v1.2.3\"), or \"latest\"")
        }
        let isLatest = version == KinhinConfig.TrimtestConfig.latest
        if !isLatest,
            version.range(of: #"^v?\d+\.\d+\.\d+([-.+][0-9A-Za-z.+-]+)?\z"#, options: .regularExpression) == nil
        {
            throw ConfigError.invalid(
                "\(key).version '\(version)' is not a release tag: name the version as MAJOR.MINOR.PATCH (v1.2.3), "
                    + "or use \"latest\"")
        }

        let checksum = raw.checksum?.trimmingCharacters(in: .whitespaces)
        if let checksum, checksum.isEmpty {
            throw ConfigError.invalid(
                "\(key).checksum must not be empty (remove the key, or paste the release's sha256)")
        }
        if isLatest, checksum != nil {
            throw ConfigError.invalid(
                "\(key).checksum cannot be set with version: latest: the asset changes with each release, so its digest "
                    + "comes from the release. Pin a version to verify one checksum.")
        }
        if !isLatest, checksum == nil {
            throw ConfigError.invalid(
                "\(key).checksum is required for a pinned version: download the asset and run `sha256sum <asset>`, or "
                    + "use version: latest")
        }
        if let checksum, !KinhinConfig.TrimtestConfig.isValidChecksum(checksum) {
            throw ConfigError.invalid(
                "\(key).checksum must be sha256: followed by 64 hex characters, got '\(checksum)'")
        }

        let repository =
            raw.repository?.trimmingCharacters(in: .whitespaces) ?? KinhinConfig.TrimtestConfig.defaultRepository
        guard repository.range(of: #"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z"#, options: .regularExpression) != nil else {
            throw ConfigError.invalid("\(key).repository must be owner/name on GitHub, got '\(repository)'")
        }

        var base: String?
        if let rawBase = raw.baseURL?.trimmingCharacters(in: .whitespaces), !rawBase.isEmpty {
            guard rawBase.lowercased().hasPrefix("https://") else {
                throw ConfigError.invalid("\(key).base_url must be an https:// URL, got '\(rawBase)'")
            }
            base = rawBase
        }
        return KinhinConfig.TrimtestConfig(
            version: version, checksum: checksum, repository: repository, baseURL: base)
    }

    /// Rejects a hand-written label this target's derived ones would duplicate: a target that bakes trimtest advertises
    /// `trimtest` and `trimtest-<version>` itself, so spelling either out would drift from `version`. Other
    /// `trimtest-…` labels are the file's own business (a pool may be named after a version, and version bumps keep
    /// old labels usable while a workflow moves over).
    static func validateTrimtestLabels(
        _ labels: [String]?, _ trimtest: KinhinConfig.TrimtestConfig?, key: String
    ) throws {
        guard let trimtest else { return }
        let derived = Set(trimtest.labels.map { $0.lowercased() })
        for label in labels ?? [] where derived.contains(label.lowercased()) {
            throw ConfigError.invalid(
                "\(key) must not include '\(label)': kinhin adds \(trimtest.labels.joined(separator: " and ")) "
                    + "from trimtest.version")
        }
    }

    /// `labels` with the release's derived labels appended, each once (a pool that inherits its section's labels may
    /// already carry them).
    static func labelsWithTrimtest(_ labels: [String]?, _ trimtest: KinhinConfig.TrimtestConfig?) -> [String]? {
        guard let trimtest else { return labels }
        var out = labels ?? []
        for label in trimtest.labels where !out.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
            out.append(label)
        }
        return out
    }

    /// `labels` without the labels `trimtest` derives — the generated ones a section adds to its own labels. A pool
    /// that inherits them but pins another release must not keep them: its own release's labels are appended instead,
    /// or the pool would advertise a version it does not bake.
    static func labelsWithoutTrimtest(_ labels: [String]?, _ trimtest: KinhinConfig.TrimtestConfig?) -> [String]? {
        guard let trimtest, let labels else { return labels }
        let derived = Set(trimtest.labels.map { $0.lowercased() })
        return labels.filter { !derived.contains($0.lowercased()) }
    }
}
