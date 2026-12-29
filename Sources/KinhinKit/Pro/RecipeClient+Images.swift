import Foundation

#if canImport(Darwin)
    import CryptoKit
#else
    import Crypto
#endif

// MARK: - Finished images

extension RecipeClient {
    /// The chunks of `chunks` the workspace doesn't have yet.
    func missingChunks(of chunks: [String], in workspace: String) async throws -> Set<String> {
        struct Request: Encodable { let chunks: [String] }
        struct Answer: Decodable { let missing: [String] }
        try RecipeName.validateWorkspace(workspace)
        let body = try JSONEncoder().encode(Request(chunks: chunks))
        let answer = try await send("POST", ["workspaces", workspace, "chunks", "check"], body: body)
        let missing = Set(try decode(Answer.self, from: answer).missing)
        guard missing.isSubset(of: chunks) else {
            throw RecipeError.unexpectedAnswer("it asks for parts this image doesn't have")
        }
        return missing
    }

    /// Stores one chunk. Sending one that is already there changes nothing.
    func putChunk(_ data: Data, sha256: String, in workspace: String) async throws {
        _ = try await send("PUT", try chunkPath(sha256, in: workspace), body: data, isChunk: true)
    }

    /// Downloads one chunk and checks it. One that arrives damaged is fetched once more.
    func chunk(_ sha256: String, in workspace: String) async throws -> Data {
        let path = try chunkPath(sha256, in: workspace)
        for _ in 0..<2 {
            let data = try await send("GET", path, isChunk: true).body
            if Self.sha256(of: data) == sha256 { return data }
        }
        throw RecipeImageError.damaged("a part of the image")
    }

    /// Makes `content` the finished image of a version. Its chunks have to be stored already.
    func putImage(
        _ content: RecipeImageContent, name: String, version: Int, in workspace: String
    ) async throws -> (image: RecipeImage, isNew: Bool) {
        struct Request: Encodable {
            let content: String
            let sha256: String
        }
        struct Answer: Decodable { let image: RecipeImage }
        let document = try content.document()
        let body = try JSONEncoder().encode(Request(content: document.text, sha256: document.sha256))
        let answer = try await send("PUT", try imagePath(name, version, in: workspace), body: body)
        let image = try decode(Answer.self, from: answer).image
        guard image.sha256 == document.sha256 else {
            throw RecipeError.unexpectedAnswer("it confirms another image than the one that was sent")
        }
        return (image, answer.status == 201)
    }

    /// What the finished image of a version is made of.
    func image(of name: String, version: Int, in workspace: String) async throws -> RecipeImageAnswer {
        struct Answer: Decodable {
            let version: RecipeVersion
            let image: RecipeImage
            let content: String
        }
        let answer = try decode(
            Answer.self, from: await send("GET", try imagePath(name, version, in: workspace)))
        try check(answer.version, isFor: name)
        guard answer.version.version == version else {
            throw RecipeError.unexpectedAnswer("it holds version \(answer.version.version), not \(version)")
        }
        let content = try RecipeImageContent.read(answer.content, sha256: answer.image.sha256)
        guard content.platform.rawValue == answer.image.platform else {
            throw RecipeError.unexpectedAnswer("it names two platforms for one image")
        }
        return RecipeImageAnswer(version: answer.version, image: answer.image, content: content)
    }

    /// Removes the finished image of a version; the recipe stays.
    public func deleteImage(of name: String, version: Int, in workspace: String) async throws {
        _ = try await send("DELETE", try imagePath(name, version, in: workspace))
    }

    /// How much of its storage the workspace uses.
    public func usage(in workspace: String) async throws -> RecipeStorageUsage {
        try RecipeName.validateWorkspace(workspace)
        return try decode(RecipeStorageUsage.self, from: await send("GET", ["workspaces", workspace, "usage"]))
    }

    static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func imagePath(_ name: String, _ version: Int, in workspace: String) throws -> [String] {
        try recipePath(workspace, name) + ["versions", String(version), "image"]
    }

    /// The hash is checked, so it can't change which route is called.
    private func chunkPath(_ sha256: String, in workspace: String) throws -> [String] {
        try RecipeName.validateWorkspace(workspace)
        guard RecipeImageContent.isHash(sha256) else {
            throw RecipeImageError.invalidContent("a chunk has a malformed name")
        }
        return ["workspaces", workspace, "chunks", sha256]
    }
}
