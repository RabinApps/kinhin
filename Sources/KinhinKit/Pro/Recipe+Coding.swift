import Foundation

// MARK: - The document's fields

extension Recipe: Codable {
    /// The one document version this kinhin reads and writes.
    static let schema = 1

    enum CodingKeys: String, CodingKey, CaseIterable {
        case schema, runtime, guest, base, platform, labels, toolchains, dockerInside, provisionScript
    }

    /// Any key, to see the ones the contract doesn't have.
    private struct AnyKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // First: a document from a newer version may differ in everything else.
        let schema = try container.decode(Int.self, forKey: .schema)
        guard schema == Self.schema else {
            throw RecipeError.invalidDocument(
                "it has version \(schema) of the recipe format, and this kinhin reads version \(Self.schema). "
                    + "Update kinhin")
        }
        let known = Set(CodingKeys.allCases.map(\.rawValue))
        let keys = try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue)
        if let unknown = keys.filter({ !known.contains($0) }).min() {
            // Never dropped in silence: the image built here would differ from the one the recipe describes.
            throw RecipeError.invalidDocument(
                "it has a field this kinhin doesn't know, '\(unknown.prefix(40))'. Update kinhin")
        }
        let platform = try container.decodeUnlessAbsent(String.self, forKey: .platform).map { value in
            // The two exact spellings only; a config also takes short ones.
            guard let platform = LinuxPlatform(rawValue: value) else {
                throw RecipeError.invalidDocument("platform must be linux/arm64 or linux/amd64")
            }
            return platform
        }
        self.init(
            runtime: try container.decode(Runtime.self, forKey: .runtime),
            guest: try container.decode(Guest.self, forKey: .guest),
            base: try container.decode(Base.self, forKey: .base),
            platform: platform,
            labels: try container.decode([String].self, forKey: .labels),
            toolchains: try container.decodeUnlessAbsent(Tools.self, forKey: .toolchains)?.config,
            dockerInside: try container.decodeUnlessAbsent(Bool.self, forKey: .dockerInside),
            provisionScript: try container.decodeUnlessAbsent(String.self, forKey: .provisionScript))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.schema, forKey: .schema)
        try container.encode(runtime, forKey: .runtime)
        try container.encode(guest, forKey: .guest)
        try container.encode(base, forKey: .base)
        try container.encodeIfPresent(platform?.rawValue, forKey: .platform)
        try container.encode(labels, forKey: .labels)
        try container.encodeIfPresent(toolchains.map(Tools.init), forKey: .toolchains)
        try container.encodeIfPresent(dockerInside, forKey: .dockerInside)
        try container.encodeIfPresent(provisionScript, forKey: .provisionScript)
    }

    /// `toolchains` as the document spells it. A release's checksum is bare hex there and `sha256:` hex in a config.
    private struct Tools: Codable {
        typealias Release = KinhinConfig.ToolchainsConfig.ReleaseSettings
        static let checksumPrefix = "sha256:"

        let config: KinhinConfig.ToolchainsConfig

        enum CodingKeys: String, CodingKey { case specs, brew, stacks, releases }

        init(_ config: KinhinConfig.ToolchainsConfig) { self.config = config }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            config = .init(
                specs: try container.decodeUnlessAbsent([String].self, forKey: .specs),
                brew: try container.decodeUnlessAbsent([String].self, forKey: .brew),
                stacks: try container.decodeUnlessAbsent([String].self, forKey: .stacks),
                releases: try container.decodeUnlessAbsent([String: Release].self, forKey: .releases)?
                    .mapValues { release in
                        var release = release
                        release.checksum = release.checksum.map { Self.checksumPrefix + Self.bare($0) }
                        return release
                    })
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encodeIfPresent(config.specs, forKey: .specs)
            try container.encodeIfPresent(config.brew, forKey: .brew)
            try container.encodeIfPresent(config.stacks, forKey: .stacks)
            let releases = config.releases?.mapValues { release in
                var release = release
                release.checksum = release.checksum.map(Self.bare)
                return release
            }
            try container.encodeIfPresent(releases, forKey: .releases)
        }

        private static func bare(_ checksum: String) -> String {
            let lower = checksum.lowercased()
            return lower.hasPrefix(checksumPrefix) ? String(lower.dropFirst(checksumPrefix.count)) : lower
        }
    }
}

extension Recipe.Base: Codable {
    enum CodingKeys: String, CodingKey { case reference, digest }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            reference: try container.decode(String.self, forKey: .reference),
            digest: try container.decodeUnlessAbsent(String.self, forKey: .digest))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(reference, forKey: .reference)
        try container.encodeIfPresent(digest, forKey: .digest)
    }
}

extension KeyedDecodingContainer {
    /// nil only when the key isn't there. `decodeIfPresent` also takes `null` for that, which the contract doesn't.
    fileprivate func decodeUnlessAbsent<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T? {
        contains(key) ? try decode(type, forKey: key) : nil
    }
}
