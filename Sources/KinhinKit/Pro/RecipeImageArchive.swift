import Foundation

/// An image as a runtime saved it: a tar archive with an OCI layout. Its blobs are read where they are in the archive;
/// nothing is unpacked, so no path in it is ever used on this machine.
struct RecipeImageArchive: Sendable {
    let config: OCIImageConfig
    let manifest: OCIDescriptor
    let configDescriptor: OCIDescriptor
    /// In the order they apply. The same one can be there twice.
    let layers: [OCIDescriptor]
    private let blobs: [String: FileRange]

    init(_ url: URL, platform: LinuxPlatform) throws {
        var blobs: [String: FileRange] = [:]
        var index: FileRange?
        var reader = TarReader(FileRange(try RandomAccessFile(url)))
        while let entry = try reader.next() {
            guard entry.kind == .file else { continue }
            if entry.path == "index.json" { index = entry.contents }
            let parts = entry.path.split(separator: "/").map(String.init)
            if parts.count == 3, parts[0] == "blobs", parts[1] == "sha256", RecipeImageContent.isHash(parts[2]) {
                blobs["sha256:\(parts[2])"] = entry.contents
            }
        }
        guard let index else {
            throw RecipeImageError.unusableArchive(
                "it was saved without an OCI layout. Docker 25 or later is needed to upload an image")
        }
        self.blobs = blobs
        manifest = try Self.manifest(in: index, blobs: blobs, platform: platform)
        let parts = try OCIManifest.read(try Self.document(manifest, in: blobs)).parts()
        (configDescriptor, layers) = parts
        config = try OCIImageConfig.read(try Self.document(parts.config, in: blobs), for: platform)
    }

    /// Where a blob is, checked against the size its descriptor states.
    func blob(_ descriptor: OCIDescriptor) throws -> FileRange { try Self.blob(descriptor, in: blobs) }

    private static func blob(_ descriptor: OCIDescriptor, in blobs: [String: FileRange]) throws -> FileRange {
        guard let range = blobs[descriptor.digest], range.count == descriptor.size else {
            throw RecipeImageError.unusableArchive(
                "a part of it isn't on this machine. Build it again, or pull it for this platform")
        }
        return range
    }

    /// A small JSON blob, checked against its digest.
    private static func document(_ descriptor: OCIDescriptor, in blobs: [String: FileRange]) throws -> Data {
        let range = try blob(descriptor, in: blobs)
        guard range.count <= OCIManifest.maxBytes else {
            throw RecipeImageError.unusableArchive("its manifest or config is too large")
        }
        let data = try range.data()
        guard "sha256:" + RecipeClient.sha256(of: data) == descriptor.digest else {
            throw RecipeImageError.unusableArchive("its manifest or config doesn't match its digest")
        }
        return data
    }

    /// Follows the layout's index to the manifest for `platform`. An index can point at another one, and lists
    /// attestations next to the images.
    private static func manifest(
        in index: FileRange, blobs: [String: FileRange], platform: LinuxPlatform
    ) throws -> OCIDescriptor {
        guard index.count <= OCIManifest.maxBytes else {
            throw RecipeImageError.unusableArchive("its index is too large")
        }
        var node = try OCIManifest.read(try index.data())
        for _ in 0..<4 {
            let listed = node.manifests ?? []
            let fitting = listed.filter {
                $0.platform?.os == "linux" && $0.platform?.architecture == platform.dockerArchitecture
            }
            // An entry without a platform is the only image there is; its config says what it runs on.
            let plain = fitting.first { ($0.platform?.variant ?? "v8") == "v8" } ?? fitting.first
            guard let next = plain ?? listed.first(where: { $0.platform == nil }) else { break }
            node = try OCIManifest.read(try document(next, in: blobs))
            if node.config != nil { return next }
        }
        throw RecipeImageError.unusableArchive("it has no version for \(platform.rawValue)")
    }
}
