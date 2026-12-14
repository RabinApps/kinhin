import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

/// Builds the two images of the guest firewall (firewall/Dockerfile) from the sources kinhin carries, on first use:
/// the Go toolchain pinned by digest, the modules by go.sum. The tag names what went into the image, so a new kinhin
/// or a new `container` release builds anew.
struct GuestFirewallImages: Sendable {
    /// Repository of the init image Apple `container` boots strict containers with.
    static let initImage = "kinhin-firewall-init"
    /// Repository of the helper image that loads the rules into a Docker container's network namespace.
    static let helperImage = "kinhin-firewall"
    /// The first build downloads the Go toolchain and the modules.
    static let buildTimeout: TimeInterval = 900

    let shell: ShellRunning
    let bin: String

    /// One build per tag at a time, however many containers ask at once.
    private static let builds = Builds()

    private actor Builds {
        private var running: [String: Task<Void, Error>] = [:]

        func build(_ tag: String, _ work: @escaping @Sendable () async throws -> Void) async throws {
            if let task = running[tag] { return try await task.value }
            let task = Task { try await work() }
            running[tag] = task
            defer { running[tag] = nil }
            try await task.value
        }
    }

    static func tag(_ repository: String, inputs: [String] = []) -> String {
        let sources = GuestFirewallSources.files.sorted { $0.key < $1.key }.flatMap { [$0.key, $0.value] }
        let digest = SHA256.hash(data: Data((sources + inputs).joined(separator: "\0").utf8))
        return repository + ":" + digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Docker

    /// The helper image's tag, building it when the daemon does not have it.
    func helper() async throws -> String {
        let tag = Self.tag(Self.helperImage)
        try await ensure(tag) { context in
            try await build(context, target: "helper", tag: tag)
        }
        return tag
    }

    // MARK: - Apple container

    /// The init image's tag, building it when it is not there. It wraps the init image the installed `container`
    /// release uses (`container system property list`), since the host and vminitd must speak the same protocol.
    func initfs() async throws -> String {
        let base = try await vminitReference()
        let tag = Self.tag(Self.initImage, inputs: [base])
        try await ensure(tag) { context in
            try await addRootFilesystem(of: base, to: context)
            // The VM's own architecture, whatever the container's (amd64 runs under Rosetta) or the environment says.
            try await build(context, target: "initfs", tag: tag, platform: "linux/arm64")
        }
        return tag
    }

    func vminitReference() async throws -> String {
        let result = try await run([bin, "system", "property", "list", "--format", "json"], timeout: 60)
        guard result.succeeded, let reference = Self.vminitReference(in: result.stdout) else {
            throw GuestFirewall.Failure(
                "`container system property list` names no init image (vminit): kinhin needs Apple container 1.7 or "
                    + "later for isolation: strict. \(result.failureExcerpt)")
        }
        return reference
    }

    /// `vminit.image` of the property list, when it is usable as an image reference in an argv.
    static func vminitReference(in properties: String) -> String? {
        struct Properties: Decodable {
            struct VMInit: Decodable { var image: String }
            var vminit: VMInit
        }
        let decoded: Properties
        do {
            decoded = try JSONDecoder().decode(Properties.self, from: Data(properties.utf8))
        } catch {
            Log.debug("firewall", "unreadable property list: \(error.localizedDescription)")
            return nil
        }
        let reference = decoded.vminit.image
        guard !reference.isEmpty, !reference.hasPrefix("-"), !reference.contains(where: \.isWhitespace) else {
            return nil
        }
        return reference
    }

    /// Puts the single layer of `reference`, the init image's root filesystem, at `context`/vminit.tar.gz.
    private func addRootFilesystem(of reference: String, to context: URL) async throws {
        let archive = context.appendingPathComponent("vminit.oci.tar")
        let layout = context.appendingPathComponent("vminit.oci", isDirectory: true)
        let save = [bin, "image", "save", reference, "--output", archive.path]
        if !(try await run(save, timeout: 300)).succeeded {
            try await require([bin, "image", "pull", reference], "pulling \(reference)")
            try await require(save, "saving \(reference)")
        }
        try FileManager.default.createDirectory(at: layout, withIntermediateDirectories: true)
        try await require(["/usr/bin/tar", "-xf", archive.path, "-C", layout.path], "unpacking \(reference)")
        let layer = try Self.rootLayer(in: layout)
        try FileManager.default.moveItem(at: layer, to: context.appendingPathComponent("vminit.tar.gz"))
        try FileManager.default.removeItem(at: layout)
        try FileManager.default.removeItem(at: archive)
    }

    /// The layer blob of an OCI layout holding one image: its index, the arm64 manifest, its only layer.
    static func rootLayer(in layout: URL) throws -> URL {
        func blob(_ descriptor: [String: Any]) throws -> URL {
            let digest = (descriptor["digest"] as? String ?? "").split(separator: ":").map(String.init)
            guard digest.count == 2, digest[0] == "sha256", digest[1].count == 64, digest[1].allSatisfy(\.isHexDigit)
            else { throw GuestFirewall.Failure("the init image archive has a malformed digest") }
            return layout.appendingPathComponent("blobs/sha256/\(digest[1])")
        }
        func object(_ url: URL) throws -> [String: Any] {
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
            return json as? [String: Any] ?? [:]
        }
        var node = try object(layout.appendingPathComponent("index.json"))
        // The layout's index points at the image's index, which points at the manifest of each platform.
        for _ in 0..<3 {
            if let layers = node["layers"] as? [[String: Any]] {
                guard layers.count == 1 else {
                    throw GuestFirewall.Failure("the init image has \(layers.count) layers; kinhin expects one")
                }
                return try blob(layers[0])
            }
            let manifests = node["manifests"] as? [[String: Any]] ?? []
            let arm64 = manifests.first { ($0["platform"] as? [String: Any])?["architecture"] as? String == "arm64" }
            guard let next = arm64 ?? manifests.first else { break }
            node = try object(blob(next))
        }
        throw GuestFirewall.Failure("the init image archive holds no arm64 image")
    }

    // MARK: - Building

    /// Runs `make` with a fresh build context holding the sources, unless `tag` is already there.
    private func ensure(_ tag: String, make: @escaping @Sendable (URL) async throws -> Void) async throws {
        if try await run([bin, "image", "inspect", tag], timeout: 60).succeeded { return }
        try await Self.builds.build(tag) {
            let context = FileManager.default.temporaryDirectory
                .appendingPathComponent("kinhin-firewall-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: context, withIntermediateDirectories: true)
            defer {
                do {
                    try FileManager.default.removeItem(at: context)
                } catch {
                    Log.debug("firewall", "could not remove the build context: \(error.localizedDescription)")
                }
            }
            for (name, text) in GuestFirewallSources.files {
                try Data((text + "\n").utf8).write(to: context.appendingPathComponent(name))
            }
            Log.info("firewall", "building \(tag), which isolation: strict needs (first time only)")
            try await make(context)
        }
    }

    private func build(_ context: URL, target: String, tag: String, platform: String? = nil) async throws {
        try await require(
            [bin, "build", "--file", context.appendingPathComponent("Dockerfile").path, "--target", target]
                + (platform.map { ["--platform", $0] } ?? []) + ["--tag", tag, context.path],
            "building \(tag)", timeout: Self.buildTimeout)
    }

    private func require(_ argv: [String], _ what: String, timeout: TimeInterval = 300) async throws {
        let result = try await run(argv, timeout: timeout)
        guard result.succeeded else { throw GuestFirewall.Failure("\(what) failed: \(result.failureExcerpt)") }
    }

    private func run(_ argv: [String], timeout: TimeInterval) async throws -> ShellResult {
        try await shell.run(argv, cwd: nil, timeout: timeout)
    }
}
