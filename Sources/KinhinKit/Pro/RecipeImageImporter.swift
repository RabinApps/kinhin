import Foundation

/// Downloads the finished image of a recipe and gives it to the runtime. `plan` changes nothing on this machine, so that
/// what it says can be read and refused; `apply` carries it out.
public struct RecipeImageImporter: Sendable {
    public struct Plan: Sendable, Equatable {
        public enum Change: Sendable, Equatable {
            /// There is no image of this name yet.
            case add
            /// Another image has the name, and loses it.
            case replace
            /// Exactly this image is there already.
            case none
        }
        public let change: Change
        public let image: RecipeImage
        /// The name it gets here.
        public let localName: String
        let runtime: Recipe.Runtime
        let content: RecipeImageContent
        let manifest: Data
        /// What had the name when the plan was made.
        let previous: RecipeImageTool.Identity?
    }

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

    // MARK: - Plan

    /// Works out what downloading the finished image of `download` as `localName` would do. Fetches only its manifest.
    public func plan(_ download: RecipeDownload, as localName: String, in workspace: String) async throws -> Plan {
        let recipe = download.recipe
        let tool = try RecipeImageTool(runtime: recipe.runtime, shell: shell)
        let name = try RecipeImageName(localName).tagged
        let answer = try await client.image(of: download.version.name, version: download.version.version, in: workspace)
        guard recipe.platform == nil || recipe.platform == answer.content.platform else {
            throw RecipeImageError.invalidContent("it is for another platform than its recipe")
        }
        let manifest = try await manifest(of: answer.content, in: workspace)
        let config = try OCIManifest.read(manifest).parts().config.digest
        let previous = try await tool.identity(of: name)
        // A runtime names an image after its manifest or its config; either tells that it is this one.
        let isThis = previous.map { !$0.digests.isDisjoint(with: [answer.content.manifest, config]) } ?? false
        return Plan(
            change: previous == nil ? .add : isThis ? .none : .replace, image: answer.image, localName: name,
            runtime: recipe.runtime, content: answer.content, manifest: manifest, previous: previous)
    }

    /// Downloads the manifest and checks that the image's parts are exactly the ones it names.
    private func manifest(of content: RecipeImageContent, in workspace: String) async throws -> Data {
        guard let blob = content.blobs.first(where: { $0.digest == content.manifest }), blob.encoding == nil,
            blob.size <= OCIManifest.maxBytes, let chunk = blob.chunks.first
        else { throw RecipeImageError.invalidContent("its manifest can't be read") }
        // `chunk` checks the hash, which for a blob of one plain chunk is the blob's digest.
        guard "sha256:\(chunk)" == blob.digest else { throw RecipeImageError.damaged("the image's manifest") }
        let data = try await client.chunk(chunk, in: workspace)
        let (config, layers) = try OCIManifest.read(data).parts()
        let sizes = Dictionary(uniqueKeysWithValues: content.blobs.map { ($0.digest, $0.size) })
        guard Set([content.manifest, config.digest] + layers.map(\.digest)) == Set(sizes.keys),
            ([config] + layers).allSatisfy({ sizes[$0.digest] == $0.size }), Int64(data.count) == blob.size
        else { throw RecipeImageError.invalidContent("its parts aren't the ones its manifest names") }
        return data
    }

    // MARK: - Apply

    /// Downloads the image, checks every part, and loads it. The runtime sees nothing before all of it has been checked.
    public func apply(
        _ plan: Plan, in workspace: String, progress: RecipeImageProgressHandler = { _ in }
    ) async throws {
        guard plan.change != .none else { return }
        let tool = try RecipeImageTool(runtime: plan.runtime, shell: shell)
        try await RecipeImageFiles.with(stateDirectory, shell: shell) { files in
            let archive = try await download(plan, files: files, workspace: workspace, progress: progress)
            guard try await tool.identity(of: plan.localName) == plan.previous else {
                throw RecipeError.changedDuringReview("the image \(plan.localName)")
            }
            progress(.loading(plan.localName))
            try await tool.load(archive)
        }
        let config = try OCIManifest.read(plan.manifest).parts().config.digest
        let platform = plan.content.platform.rawValue
        guard let loaded = try await tool.identity(of: plan.localName) else {
            throw RecipeImageError.notLoaded("there is no \(plan.localName) now")
        }
        guard loaded.platforms.contains(platform) else {
            throw RecipeImageError.notLoaded("\(plan.localName) isn't for \(platform)")
        }
        // Apple's tool wraps the image in an index of its own, and may show only the digest of that.
        guard plan.runtime == .container || !loaded.digests.isDisjoint(with: [plan.content.manifest, config]) else {
            throw RecipeImageError.notLoaded("\(plan.localName) is still another image")
        }
    }

    /// Writes the image as an archive every version of the runtimes can load: an OCI layout, and the list Docker used
    /// before it.
    private func download(
        _ plan: Plan, files: RecipeImageFiles, workspace: String, progress: RecipeImageProgressHandler
    ) async throws -> URL {
        let (config, layers) = try OCIManifest.read(plan.manifest).parts()
        let name = try RecipeImageName(plan.localName)
        let url = files.url("image.tar")
        var writer = try TarWriter(creating: url)
        try writer.file("oci-layout", Data(#"{"imageLayoutVersion":"1.0.0"}"#.utf8))
        try writer.directory("blobs")
        try writer.directory("blobs/sha256")
        var done: Int64 = 0
        progress(.downloading(done: 0, of: plan.image.size))
        for blob in plan.content.blobs {
            try writer.beginFile(Self.path(blob.digest), size: blob.size)
            let start = try writer.position()
            try await write(blob, to: writer, files: files, workspace: workspace) {
                done += $0
                progress(.downloading(done: min(done, plan.image.size), of: plan.image.size))
            }
            guard try writer.position() - start == blob.size,
                "sha256:" + (try FileRange(try RandomAccessFile(url), offset: start, count: blob.size).sha256())
                    == blob.digest
            else { throw RecipeImageError.damaged("a layer of the image") }
            if blob.digest == config.digest {
                let range = FileRange(try RandomAccessFile(url), offset: start, count: blob.size)
                guard range.count <= OCIManifest.maxBytes else {
                    throw RecipeImageError.invalidContent("its config is too large")
                }
                _ = try OCIImageConfig.read(try range.data(), for: plan.content.platform)
            }
            try writer.endFile()
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let manifest = OCIDescriptor(
            mediaType: try OCIManifest.read(plan.manifest).mediaType ?? OCIManifest.mediaType,
            digest: plan.content.manifest, size: Int64(plan.manifest.count),
            annotations: [
                "com.apple.containerization.image.name": name.full, "io.containerd.image.name": name.full,
                "org.opencontainers.image.ref.name": name.tag,
            ])
        try writer.file("index.json", try encoder.encode(Index(manifests: [manifest])))
        let legacy = LegacyImage(
            Config: Self.path(config.digest), RepoTags: [name.tagged], Layers: layers.map { Self.path($0.digest) })
        try writer.file("manifest.json", try encoder.encode([legacy]))
        try writer.finish()
        return url
    }

    private struct Index: Encodable {
        let schemaVersion = 2
        let mediaType = "application/vnd.oci.image.index.v1+json"
        let manifests: [OCIDescriptor]
    }

    private struct LegacyImage: Encodable {
        let Config: String
        let RepoTags: [String]
        let Layers: [String]
    }

    /// The digest was checked to be hex, so this stays inside the archive.
    private static func path(_ digest: String) -> String { "blobs/sha256/\(digest.dropFirst("sha256:".count))" }

    /// Adds a blob's own bytes to the archive, one chunk in memory at a time.
    private func write(
        _ blob: RecipeImageContent.Blob, to writer: TarWriter, files: RecipeImageFiles, workspace: String,
        received: (Int64) -> Void
    ) async throws {
        var packed: FileHandle?
        let url = files.url("layer.gz")
        if blob.encoding == .gzip {
            try Paths.writePrivateFile(Data(), to: url)
            packed = try FileHandle(forWritingTo: url)
        }
        var remaining = blob.size
        for (index, name) in blob.chunks.enumerated() {
            try Task.checkCancellation()
            let data = try await client.chunk(name, in: workspace)
            guard index == blob.chunks.count - 1 || data.count == RecipeImageContent.chunkBytes else {
                throw RecipeImageError.invalidContent("a chunk has the wrong size")
            }
            if let packed {
                try packed.write(contentsOf: data)
            } else {
                remaining -= Int64(data.count)
                guard remaining >= 0 else { throw RecipeImageError.invalidContent("a part is larger than it says") }
                try writer.append(data)
            }
            received(Int64(data.count))
        }
        guard let packed else { return }
        try packed.close()
        defer { files.delete(url) }
        // One byte more than there should be, so that a part that is too large shows, and can't fill the disk.
        try await files.decompress(
            FileRange(try RandomAccessFile(url)), appendingTo: writer.url.lastPathComponent, limit: blob.size + 1)
    }
}
