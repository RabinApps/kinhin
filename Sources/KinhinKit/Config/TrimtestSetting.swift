import Foundation

/// A `trimtest:` block as written, carried through the config editors so rewriting a section never drops it.
///
/// The editors work from the file's raw shape rather than the validated model: a block that was already accepted has to
/// come back out with the same keys (`auto_update:` included) even though the model normalises it to `version: latest`.
public struct TrimtestSetting: Equatable, Sendable {
    public var version: String?
    public var checksum: String?
    public var repository: String?
    /// `base_url:` — the release mirror's prefix.
    public var baseURL: String?
    /// `auto_update:` as written (the original spelling of `version: latest`).
    public var autoUpdate: Bool?

    public init(
        version: String? = nil, checksum: String? = nil, repository: String? = nil, baseURL: String? = nil,
        autoUpdate: Bool? = nil
    ) {
        self.version = version
        self.checksum = checksum
        self.repository = repository
        self.baseURL = baseURL
        self.autoUpdate = autoUpdate
    }

    /// The raw block, when the file has one.
    init?(_ raw: PartialConfig.PartialTrimtest?) {
        guard let raw else { return nil }
        self.init(
            version: raw.version, checksum: raw.checksum, repository: raw.repository, baseURL: raw.baseURL,
            autoUpdate: raw.autoUpdate)
    }

    /// A validated block, as the model holds it (a rewritten `latest` writes `version: latest`).
    init(_ config: KinhinConfig.TrimtestConfig) {
        self.init(
            version: config.version, checksum: config.checksum, repository: config.repository, baseURL: config.baseURL)
    }

    /// `trimtest:` as block YAML at `indent`: the key, then every value the file set two spaces deeper.
    public func lines(indent: String, key: String = "trimtest") -> [String] {
        var lines = ["\(indent)\(key):"]
        let inner = indent + "  "
        if let version { lines.append("\(inner)version: \(YAMLText.quoted(version))") }
        if let checksum { lines.append("\(inner)checksum: \(YAMLText.quoted(checksum))") }
        if let repository { lines.append("\(inner)repository: \(YAMLText.quoted(repository))") }
        if let baseURL { lines.append("\(inner)base_url: \(YAMLText.quoted(baseURL))") }
        if let autoUpdate { lines.append("\(inner)auto_update: \(autoUpdate)") }
        return lines
    }
}
