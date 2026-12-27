import Foundation

/// The `docker` or `container` command that holds the images of a recipe's runtime.
struct RecipeImageTool: Sendable {
    /// What a runtime says about an image. Two answers that differ are two images.
    struct Identity: Sendable, Equatable {
        let text: String
        /// Every digest it names: of the manifest, or of the config, depending on the runtime's storage.
        let digests: Set<String>
        /// `linux/arm64` and so on.
        let platforms: Set<String>
    }

    /// Reading or writing tens of gigabytes.
    static let transferTimeout: TimeInterval = 3600

    let runtime: Recipe.Runtime
    let shell: ShellRunning
    let binary: String

    init(runtime: Recipe.Runtime, shell: ShellRunning) throws {
        self.shell = shell
        self.runtime = runtime
        switch runtime {
        case .docker: binary = DockerRuntime.resolvedBinaryPath
        case .container: binary = AppleContainerRuntime.resolvedBinaryPath
        case .tart:
            throw RecipeImageError.notShareable(
                "a Tart image can't be uploaded, and neither can macOS: only the recipe is saved. Leave --with-image "
                    + "out")
        }
    }

    private var command: String { runtime == .docker ? "docker" : "container" }

    /// The image called `image`, nil when there is none.
    func identity(of image: String) async throws -> Identity? {
        let format = runtime == .docker ? ["--format", "{{.Id}} {{.Os}}/{{.Architecture}}"] : []
        let result = try await shell.run([binary, "image", "inspect"] + format + [image], cwd: nil, timeout: 60)
        guard result.succeeded else {
            // The command fails in the same way for a missing image and for a runtime that isn't running.
            let probe = try await shell.run([binary, "image", "ls", "--quiet"], cwd: nil, timeout: 60)
            guard probe.succeeded else {
                throw RecipeImageError.toolFailed(doing: "\(command) image ls", output: probe.failureExcerpt)
            }
            return nil
        }
        let text = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        if runtime == .docker {
            let parts = text.split(separator: " ").map(String.init)
            return Identity(text: text, digests: Set(parts.prefix(1)), platforms: Set(parts.dropFirst()))
        }
        // Its layout differs between releases, so the parts are looked for wherever they are.
        // Not ignored: text that isn't JSON has no digests and no platforms, which no image passes for.
        let json = try? JSONSerialization.jsonObject(with: Data(text.utf8))
        var (digests, platforms) = (Set<String>(), Set<String>())
        Self.collect(json as Any, &digests, &platforms)
        return Identity(text: text, digests: digests, platforms: platforms)
    }

    private static func collect(_ value: Any, _ digests: inout Set<String>, _ platforms: inout Set<String>) {
        if let list = value as? [Any] { return list.forEach { collect($0, &digests, &platforms) } }
        guard let object = value as? [String: Any] else { return }
        if let digest = object["digest"] as? String { digests.insert(digest) }
        if let os = object["os"] as? String, let architecture = object["architecture"] as? String {
            platforms.insert("\(os)/\(architecture)")
        }
        object.values.forEach { collect($0, &digests, &platforms) }
    }

    /// Writes the image to `url` as a tar archive of an OCI layout.
    func save(_ image: String, platform: LinuxPlatform, to url: URL) async throws {
        func save(_ options: [String]) async throws -> ShellResult {
            try await shell.run(
                [binary, "image", "save"] + options + ["--output", url.path, image], cwd: nil,
                timeout: Self.transferTimeout)
        }
        var result = try await save(["--platform", platform.rawValue])
        // Before Docker 28 there is no such option, and an image has one platform.
        if !result.succeeded, result.stderr.contains("--platform") || result.stderr.contains("API version") {
            result = try await save([])
        }
        guard result.succeeded else {
            throw RecipeImageError.toolFailed(doing: "\(command) image save", output: result.failureExcerpt)
        }
    }

    /// Reads the images of an archive into the runtime.
    func load(_ url: URL) async throws {
        let result = try await shell.run(
            [binary, "image", "load", "--input", url.path], cwd: nil, timeout: Self.transferTimeout)
        guard result.succeeded else {
            throw RecipeImageError.toolFailed(doing: "\(command) image load", output: result.failureExcerpt)
        }
    }
}
