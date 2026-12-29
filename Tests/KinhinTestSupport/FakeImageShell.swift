import Foundation
import Synchronization

@testable import KinhinKit

/// `docker` or `container` with images that are only files: `image save` copies one out, `image load` reads one in the
/// way the runtime does (by the names in the archive), and `image inspect` answers for what is there. Every other
/// command really runs, since moving an image goes through `gzip`.
final class FakeImageShell: ShellRunning {
    struct Image: Sendable {
        var archive: Data
        var id: String
        var platform = "linux/amd64"
    }

    private struct State {
        var images: [String: Image] = [:]
        var calls: [[String]] = []
        var refusesPlatform = false
        var isDown = false
    }
    private let state = Mutex(State())

    var images: [String: Image] {
        get { state.withLock { $0.images } }
        set { state.withLock { $0.images = newValue } }
    }
    /// The commands of the runtime, without the path to it.
    var calls: [[String]] { state.withLock { $0.calls } }
    /// Like Docker before version 28.
    var refusesPlatform: Bool {
        get { state.withLock { $0.refusesPlatform } }
        set { state.withLock { $0.refusesPlatform = newValue } }
    }
    /// Every command fails, as without a daemon.
    var isDown: Bool {
        get { state.withLock { $0.isDown } }
        set { state.withLock { $0.isDown = newValue } }
    }

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        guard argv.count > 2, argv[1] == "image" else { return try await Shell().run(argv, cwd: cwd, timeout: timeout) }
        state.withLock { $0.calls.append(Array(argv.dropFirst())) }
        let isDocker = argv[0].hasSuffix("docker")
        func failure(_ text: String) -> ShellResult { ShellResult(exitCode: 1, stdout: "", stderr: text) }
        if isDown { return failure("Cannot connect to the daemon") }
        let last = argv[argv.count - 1]
        switch argv[2] {
        case "ls": return ShellResult(exitCode: 0, stdout: "", stderr: "")
        case "inspect":
            guard let image = images[last] else { return failure("No such image: \(last)") }
            let parts = image.platform.split(separator: "/")
            let text =
                isDocker
                ? "\(image.id) \(image.platform)\n"
                : #"[{"index":{"digest":"\#(image.id)"},"variants":[{"platform":{"os":"\#(parts[0])","#
                    + #""architecture":"\#(parts[1])"}}]}]"#
            return ShellResult(exitCode: 0, stdout: text, stderr: "")
        case "save":
            if refusesPlatform, argv.contains("--platform") { return failure("unknown flag: --platform") }
            let name = last.contains(":") ? last : "\(last):latest"
            guard let image = images[name], let output = argv.firstIndex(of: "--output") else {
                return failure("No such image: \(last)")
            }
            try image.archive.write(to: URL(fileURLWithPath: argv[output + 1]))
            return ShellResult(exitCode: 0, stdout: "", stderr: "")
        case "load":
            let url = URL(fileURLWithPath: last)
            let files = try ImageArchive.files(in: url)
            let index = try JSONDecoder().decode(OCIManifest.self, from: files["index.json"] ?? Data())
            let list = try JSONSerialization.jsonObject(with: files["manifest.json"] ?? Data()) as? [[String: Any]]
            guard let manifest = index.manifests?.first, let name = (list?.first?["RepoTags"] as? [String])?.first
            else {
                return failure("invalid archive")
            }
            let archive = try Data(contentsOf: url)
            state.withLock { $0.images[name] = Image(archive: archive, id: manifest.digest) }
            return ShellResult(exitCode: 0, stdout: "Loaded image: \(name)", stderr: "")
        default: return failure("unknown command")
        }
    }
}

/// Builds and reads small image archives, as `image save` writes them.
enum ImageArchive {
    struct File {
        var path: String
        var text = ""
        var data: Data { Data(text.utf8) }
    }

    /// A tar archive of plain files, as a layer has them.
    static func layer(_ files: [File]) throws -> Data {
        try withTemporaryFile { url in
            var writer = try TarWriter(creating: url)
            for file in files {
                if file.path.hasSuffix("/") {
                    try writer.directory(String(file.path.dropLast()))
                } else {
                    try writer.file(file.path, file.data)
                }
            }
            try writer.finish()
        }
    }

    /// An image with `layers`, given as the runtime stores them: compressed or not.
    static func image(
        _ layers: [Data], platform: String = "linux/amd64", env: [String] = ["PATH=/usr/bin"], history: [String] = [],
        layerType: String = "application/vnd.oci.image.layer.v1.tar+gzip"
    ) throws -> FakeImageShell.Image {
        let parts = platform.split(separator: "/").map(String.init)
        let config = try json([
            "os": parts[0], "architecture": parts[1], "config": ["Env": env],
            "history": history.map { ["created_by": $0] },
        ])
        func descriptor(_ type: String, _ data: Data) -> [String: Any] {
            ["mediaType": type, "digest": digest(data), "size": data.count]
        }
        let manifest = try json([
            "schemaVersion": 2, "mediaType": OCIManifest.mediaType,
            "config": descriptor("application/vnd.oci.image.config.v1+json", config),
            "layers": layers.map { descriptor(layerType, $0) },
        ])
        // As Docker does it: the layout's index points at the image's, which also lists an attestation.
        var entry = descriptor(OCIManifest.mediaType, manifest)
        entry["platform"] = ["os": parts[0], "architecture": parts[1]]
        var attestation = descriptor(OCIManifest.mediaType, Data("{}".utf8))
        attestation["platform"] = ["os": "unknown", "architecture": "unknown"]
        let inner = try json(["schemaVersion": 2, "manifests": [attestation, entry]])
        let index = try json([
            "schemaVersion": 2, "manifests": [descriptor("application/vnd.oci.image.index.v1+json", inner)],
        ])
        let archive = try withTemporaryFile { url in
            var writer = try TarWriter(creating: url)
            for blob in [config, manifest, inner] + layers {
                try writer.file("blobs/sha256/\(digest(blob).dropFirst(7))", blob)
            }
            try writer.file("index.json", index)
            try writer.finish()
        }
        return FakeImageShell.Image(archive: archive, id: digest(inner), platform: platform)
    }

    static func files(in url: URL) throws -> [String: Data] {
        var reader = TarReader(FileRange(try RandomAccessFile(url)))
        var files: [String: Data] = [:]
        while let entry = try reader.next() {
            if entry.kind == .file { files[entry.path] = try entry.contents.data() }
        }
        return files
    }

    static func digest(_ data: Data) -> String { "sha256:" + RecipeClient.sha256(of: data) }

    static func json(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    private static func withTemporaryFile(_ write: (URL) throws -> Void) throws -> Data {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("image-\(UUID().uuidString).tar")
        defer {
            bestEffort("tests", "removing \(url.lastPathComponent)") { try FileManager.default.removeItem(at: url) }
        }
        try write(url)
        return try Data(contentsOf: url)
    }
}
