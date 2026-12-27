import Foundation

/// Uploads the finished image of a recipe: has the runtime save it to a file, checks that nothing in it must stay here,
/// and sends the parts the service doesn't have yet.
public struct RecipeImageExporter: Sendable {
    /// How often parts that went missing on the server are sent again.
    private static let rounds = 3

    let client: RecipeClient
    let shell: ShellRunning
    let stateDirectory: URL

    public init(
        client: RecipeClient, shell: ShellRunning = Shell.processGroup, stateDirectory: URL = Paths.stateDirectory
    ) {
        self.client = client
        self.shell = shell
        self.stateDirectory = stateDirectory
    }

    /// An image that was checked and cut into chunks. Its files are there only during `prepare`.
    public struct Prepared: Sendable {
        /// Findings the person chose to upload anyway.
        public let allowedSecrets: [String]
        /// The bytes that are stored for it.
        public let size: Int64
        let content: RecipeImageContent
        let chunks: [String: FileRange]
    }

    /// Whether the image of a recipe can be uploaded at all. Costs nothing, so it is asked before anything else.
    public static func check(_ recipe: Recipe) throws {
        _ = try RecipeImageTool(runtime: recipe.runtime, shell: Shell())
    }

    /// Reads and checks the local image called `image`, and hands it to `body`. Nothing is sent before the whole image
    /// has been checked. `build` is the command that makes the image, for the message when it isn't there.
    public func prepare<T>(
        _ image: String, of recipe: Recipe, build: String, allowSecrets: Bool = false,
        progress: RecipeImageProgressHandler = { _ in }, _ body: (Prepared) async throws -> T
    ) async throws -> T {
        let tool = try RecipeImageTool(runtime: recipe.runtime, shell: shell)
        let platform = recipe.platform ?? .native
        guard try await tool.identity(of: try RecipeImageName(image).tagged) != nil else {
            throw RecipeImageError.notHere(image: image, build: build)
        }
        return try await RecipeImageFiles.with(stateDirectory, shell: shell) { files in
            progress(.exporting(image))
            let url = files.url("image.tar")
            try await tool.save(image, platform: platform, to: url)
            let archive = try RecipeImageArchive(url, platform: platform)
            let secrets = try await check(archive, files: files, progress: progress)
            guard secrets.isEmpty || allowSecrets else { throw RecipeImageError.secretsFound(secrets) }
            let (content, chunks) = try await pack(archive, platform: platform, files: files)
            // The document is checked against the service's limits before anything is sent.
            _ = try content.document()
            return try await body(
                Prepared(
                    allowedSecrets: secrets, size: chunks.values.reduce(0) { $0 + $1.count }, content: content,
                    chunks: chunks))
        }
    }

    // MARK: - Checking

    /// Searches every layer and the config. Returns the likely secrets; Apple software throws.
    private func check(
        _ archive: RecipeImageArchive, files: RecipeImageFiles, progress: RecipeImageProgressHandler
    ) async throws -> [String] {
        var scan = RecipeImageScan()
        scan.scan(archive.config)
        for (index, layer) in archive.layers.enumerated() {
            progress(.checking(layer: index + 1, of: archive.layers.count))
            let blob = try archive.blob(layer)
            guard "sha256:" + (try blob.sha256()) == layer.digest else {
                throw RecipeImageError.unusableArchive("layer \(index + 1) doesn't match its digest")
            }
            switch try Self.packing(of: blob, number: index + 1) {
            case .none: try scan.scan(layer: blob, number: index + 1)
            case .gzip:
                let url = try await files.decompress(blob, to: "layer.tar")
                defer { files.delete(url) }
                try scan.scan(layer: FileRange(try RandomAccessFile(url)), number: index + 1)
            }
        }
        guard scan.appleSoftware.isEmpty else { throw RecipeImageError.appleSoftware(scan.appleSoftware) }
        return scan.secrets
    }

    private enum Packing { case none, gzip }

    /// By the first bytes, whatever the manifest calls it.
    private static func packing(of blob: FileRange, number: Int) throws -> Packing {
        let start = [UInt8](try blob.file.read(at: blob.offset, count: Int(min(4, blob.count))))
        if start.starts(with: [0x1F, 0x8B]) { return .gzip }
        if start == [0x28, 0xB5, 0x2F, 0xFD] {
            throw RecipeImageError.unreadableLayer(
                "layer \(number) is compressed with zstd. Build the image again with gzip layers")
        }
        return .none
    }

    // MARK: - Packing

    /// Lists the image's parts as chunks. A layer the runtime keeps uncompressed is compressed first.
    private func pack(
        _ archive: RecipeImageArchive, platform: LinuxPlatform, files: RecipeImageFiles
    ) async throws -> (RecipeImageContent, [String: FileRange]) {
        var blobs: [RecipeImageContent.Blob] = []
        var chunks: [String: FileRange] = [:]
        var done: Set<String> = []
        let layers = Set(archive.layers.map(\.digest))
        for part in [archive.manifest, archive.configDescriptor] + archive.layers
        where done.insert(part.digest).inserted {
            let blob = try archive.blob(part)
            var stored = blob
            var encoding: RecipeImageContent.Encoding?
            if layers.contains(part.digest), try Self.packing(of: blob, number: 0) == .none {
                let url = try await files.compress(blob, to: "\(done.count).gz")
                stored = FileRange(try RandomAccessFile(url))
                encoding = .gzip
            }
            let names = try stored.pieces(of: RecipeImageContent.chunkBytes).map { piece in
                let name = try piece.sha256()
                chunks[name] = piece
                return name
            }
            blobs.append(.init(digest: part.digest, size: blob.count, encoding: encoding, chunks: names))
        }
        return (RecipeImageContent(platform: platform, manifest: archive.manifest.digest, blobs: blobs), chunks)
    }

    // MARK: - Uploading

    /// Sends what is missing and makes it the finished image of `version`. `isNew` is false when the version already had
    /// exactly this one.
    public func upload(
        _ prepared: Prepared, as name: String, version: Int, in workspace: String,
        progress: RecipeImageProgressHandler = { _ in }
    ) async throws -> (image: RecipeImage, isNew: Bool) {
        var missing = try await client.missingChunks(of: prepared.chunks.keys.sorted(), in: workspace)
        for _ in 0..<Self.rounds {
            try await send(missing, of: prepared, in: workspace, progress: progress)
            do {
                return try await client.putImage(prepared.content, name: name, version: version, in: workspace)
            } catch RecipeError.service(let failure) where failure.code == .missingChunks {
                // Removed on the server between the question and now. Only what this image has is ever sent.
                missing = Set(failure.missing).intersection(prepared.chunks.keys)
                guard !missing.isEmpty else { throw RecipeError.service(failure) }
            }
        }
        throw RecipeImageError.partsMissing(missing.count)
    }

    private func send(
        _ missing: Set<String>, of prepared: Prepared, in workspace: String, progress: RecipeImageProgressHandler
    ) async throws {
        var done = prepared.size - missing.reduce(0) { $0 + (prepared.chunks[$1]?.count ?? 0) }
        progress(.uploading(done: done, of: prepared.size))
        // In the order of the image, so that one that is interrupted has whole layers.
        for name in prepared.content.blobs.flatMap(\.chunks) {
            guard missing.contains(name), let range = prepared.chunks[name] else { continue }
            try Task.checkCancellation()
            try await client.putChunk(try range.data(), sha256: name, in: workspace)
            done += range.count
            progress(.uploading(done: done, of: prepared.size))
        }
    }
}
