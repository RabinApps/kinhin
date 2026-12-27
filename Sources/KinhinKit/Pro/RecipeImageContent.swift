import Foundation

/// The parts a finished image is stored in: the blobs of its OCI layout, each cut into chunks named by their hash.
/// Like a recipe, the service keeps it as one string.
struct RecipeImageContent: Sendable, Equatable {
    static let schema = 1
    /// The size of every chunk but a blob's last.
    static let chunkBytes = 33_554_432
    static let maxBlobs = 500
    static let maxChunks = 1000
    /// More than the largest document within the limits above.
    static let maxBytes = 1_048_576

    enum Encoding: String, Sendable { case gzip }

    struct Blob: Sendable, Equatable {
        /// `sha256:` and the hash of the blob's own bytes.
        let digest: String
        /// How many bytes that is.
        let size: Int64
        /// How the chunks are packed, when they aren't the blob's bytes as they are.
        var encoding: Encoding?
        let chunks: [String]
    }

    let platform: LinuxPlatform
    /// The digest of the image manifest, which is one of the blobs.
    let manifest: String
    let blobs: [Blob]

    /// The document's text and its hash.
    func document() throws -> (text: String, sha256: String) {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let text = String(decoding: try encoder.encode(self), as: UTF8.self)
        return (text, RecipeDocument.sha256(of: text))
    }

    /// Reads a downloaded document. Its hash is checked before anything looks inside.
    static func read(_ text: String, sha256 expected: String) throws -> RecipeImageContent {
        guard text.utf8.count <= maxBytes else { throw RecipeImageError.invalidContent("its document is too large") }
        guard RecipeDocument.sha256(of: text) == expected else {
            throw RecipeImageError.damaged("the list of the image's parts")
        }
        let content: RecipeImageContent
        do {
            content = try JSONDecoder().decode(RecipeImageContent.self, from: Data(text.utf8))
        } catch let error as RecipeImageError {
            throw error
        } catch {
            throw RecipeImageError.invalidContent("its document isn't what the contract says")
        }
        try content.validate()
        return content
    }

    private func validate() throws {
        func refuse(_ why: String) -> RecipeImageError { .invalidContent(why) }
        guard blobs.count <= Self.maxBlobs, blobs.reduce(0, { $0 + $1.chunks.count }) <= Self.maxChunks else {
            throw RecipeImageError.tooLarge
        }
        for blob in blobs {
            guard Self.isDigest(blob.digest) else { throw refuse("a part has a malformed digest") }
            guard blob.size > 0, !blob.chunks.isEmpty else { throw refuse("a part is empty") }
            guard blob.chunks.allSatisfy(Self.isHash) else { throw refuse("a chunk has a malformed name") }
            let needed = (blob.size - 1) / Int64(Self.chunkBytes) + 1
            guard blob.encoding != nil || Int64(blob.chunks.count) == needed else {
                throw refuse("a part's size doesn't fit its chunks")
            }
        }
        guard Set(blobs.map(\.digest)).count == blobs.count else { throw refuse("a part is listed twice") }
        guard blobs.contains(where: { $0.digest == manifest }) else { throw refuse("its manifest is missing") }
    }

    /// 64 lowercase hex digits.
    static func isHash(_ text: String) -> Bool {
        text.utf8.count == 64
            && text.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
    }

    static func isDigest(_ text: String) -> Bool { text.hasPrefix("sha256:") && isHash(String(text.dropFirst(7))) }
}

// MARK: - The document's fields

extension RecipeImageContent: Codable {
    private enum CodingKeys: String, CodingKey, CaseIterable { case schema, platform, manifest, blobs }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // First: a document from a newer version may differ in everything else.
        guard try container.decode(Int.self, forKey: .schema) == Self.schema else {
            throw RecipeImageError.invalidContent("it is in a newer format. Update kinhin")
        }
        try Self.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.rawValue))
        guard let platform = LinuxPlatform(rawValue: try container.decode(String.self, forKey: .platform)) else {
            throw RecipeImageError.invalidContent("its platform must be linux/arm64 or linux/amd64")
        }
        self.init(
            platform: platform, manifest: try container.decode(String.self, forKey: .manifest),
            blobs: try container.decode([Blob].self, forKey: .blobs))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.schema, forKey: .schema)
        try container.encode(platform.rawValue, forKey: .platform)
        try container.encode(manifest, forKey: .manifest)
        try container.encode(blobs, forKey: .blobs)
    }

    fileprivate static func refuseUnknownKeys(in decoder: Decoder, known: [String]) throws {
        let keys = try decoder.container(keyedBy: AnyCodingKey.self).allKeys.map(\.stringValue)
        guard Set(keys).isSubset(of: known) else {
            throw RecipeImageError.invalidContent("it has a field this kinhin doesn't know. Update kinhin")
        }
    }
}

extension RecipeImageContent.Blob: Codable {
    private enum CodingKeys: String, CodingKey, CaseIterable { case digest, size, encoding, chunks }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try RecipeImageContent.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.rawValue))
        let encoding = try container.decodeUnlessAbsent(String.self, forKey: .encoding).map { value in
            guard let encoding = RecipeImageContent.Encoding(rawValue: value) else {
                throw RecipeImageError.invalidContent(
                    "a part is packed in a way this kinhin can't unpack. Update kinhin")
            }
            return encoding
        }
        self.init(
            digest: try container.decode(String.self, forKey: .digest),
            size: try container.decode(Int64.self, forKey: .size), encoding: encoding,
            chunks: try container.decode([String].self, forKey: .chunks))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(digest, forKey: .digest)
        try container.encode(size, forKey: .size)
        try container.encodeIfPresent(encoding?.rawValue, forKey: .encoding)
        try container.encode(chunks, forKey: .chunks)
    }
}
