import Foundation
import KinhinKit

// MARK: - kinhin recipe save

extension RecipeCommand {
    private struct SaveDocument: Encodable {
        let server: String
        let workspace: String
        let version: RecipeVersion
        /// false when the latest version was already the same.
        let saved: Bool
        /// The finished image that was uploaded, with `--with-image`.
        let image: RecipeImage?
        let notes: [String]
    }

    func save(_ args: [String]) async throws {
        let name = try name(in: args, for: "save")
        let source = try Self.source(in: args)
        let guest = try Self.guest(in: args)
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            throw CLIError(
                "there is no config yet, so there is no image to save. Run: kinhin config init", exit: .config)
        }
        let config = try ConfigLoader.parse(String(contentsOf: configURL, encoding: .utf8), host: host)
        let export = RecipeExport(config: config, stateDirectory: stateDirectory)
        var (recipe, notes) = try export.recipe(from: source, guest: guest)
        let withImage = hasFlag("--with-image", in: args)
        if withImage { try RecipeImageExporter.check(recipe) }
        let findings = RecipeSecretScan.scan(recipe)
        if !findings.isEmpty {
            guard hasFlag("--allow-secrets", in: args) else {
                throw CLIError(
                    RecipeError.secretsFound(findings).localizedDescription
                        + "\nLet the script read secrets when the image is built instead of holding them. If these are "
                        + "none, add --allow-secrets")
            }
            notes.append(
                "saved with \(findings.count) likely secret(s), as you asked. Everybody in the workspace can read them")
        }

        let session = try session(args)
        let workspace = try await session.workspace(named: flag("--workspace", in: args))
        let parent =
            hasFlag("--force", in: args)
            ? try await latestVersion(of: name, session: session, workspace: workspace)
            : history.lastSeen(name, workspace: workspace, server: session.server)
        var isNew = false
        func saveRecipe() async throws -> RecipeVersion {
            do {
                let (version, new) = try await session.client.save(recipe, name: name, parent: parent, in: workspace)
                isNew = new
                history.record(version.version, of: name, workspace: workspace, server: session.server)
                return version
            } catch RecipeError.service(let failure) where failure.code == .versionConflict {
                throw Self.conflict(failure, name: name, parent: parent)
            }
        }
        var saved: RecipeVersion?
        var image: RecipeImage?
        if withImage {
            image = try await uploadImage(
                of: source, recipe: recipe, export: export, session: session, workspace: workspace, args: args
            ) {
                let version = try await saveRecipe()
                saved = version
                return version
            }
        }
        let version: RecipeVersion
        if let saved { version = saved } else { version = try await saveRecipe() }

        if hasFlag("--json", in: args) {
            try json(
                SaveDocument(
                    server: session.server.origin, workspace: workspace, version: version, saved: isNew, image: image,
                    notes: notes))
            return
        }
        for text in notes { note(text) }
        out(
            isNew
                ? "saved '\(version.name)' as version \(version.version)"
                : "'\(version.name)' is unchanged; version \(version.version) is the latest")
        recipe.provisionScript = nil  // printed in full by `show`; here a summary is enough
        for line in RecipeText.summary(recipe) { out("  \(line)") }
        if let image { out("  image:      \(RecipeText.image(image))") }
        out(
            "use it on another machine with: kinhin recipe use \(version.name)" + (image == nil ? "" : " --download"))
    }

    /// The newest version there is, read from the list of versions: downloading the document would show up in the
    /// workspace's activity as somebody reading the recipe.
    private func latestVersion(of name: String, session: RecipeSession, workspace: String) async throws -> Int {
        do {
            return try await session.client.versions(of: name, in: workspace).map(\.version).max() ?? 0
        } catch RecipeError.service(let failure) where failure.code == .notFound {
            return 0
        }
    }

    private static func conflict(_ failure: RecipeServiceFailure, name: String, parent: Int) -> CLIError {
        if failure.latestVersion == 0 {
            return CLIError(
                "'\(name)' was deleted after you last saw it, so nothing was saved. To save it as a new recipe, run the "
                    + "same command with --force", exit: .runtime)
        }
        let latest = failure.latestVersion.map { " (version \($0))" } ?? ""
        let seen =
            parent == 0 ? "this machine hasn't seen it yet" : "the last one this machine saw is version \(parent)"
        return CLIError(
            "\(failure.message) The latest\(latest) isn't yours: \(seen). Nothing was saved.\n"
                + "  see it:         kinhin recipe show \(name)\n"
                + "  save over it:   run the same command with --force", exit: .runtime)
    }

    // MARK: - Which image

    static func source(in args: [String]) throws -> RecipeSource {
        let image = flag("--image", in: args)
        let pool = flag("--pool", in: args)
        let container = hasFlag("--container", in: args)
        let docker = hasFlag("--docker", in: args)
        guard [image != nil, container, docker].filter({ $0 }).count <= 1 else {
            throw CLIError("--image, --container and --docker each name another image; use one of them", exit: .usage)
        }
        if pool != nil, !container { throw CLIError("--pool goes with --container", exit: .usage) }
        if container { return .container(pool: pool) }
        if docker { return .docker }
        return image.map { .tartImage($0) } ?? .tartPrimary
    }

    static func guest(in args: [String]) throws -> GuestOS? {
        guard let raw = flag("--guest", in: args) else { return nil }
        guard !hasFlag("--container", in: args), !hasFlag("--docker", in: args) else {
            throw CLIError("--guest is for Tart images; a container always runs Linux", exit: .usage)
        }
        switch raw.lowercased() {
        case "macos": return .macOS
        case "linux": return .linux
        default: throw CLIError("--guest is macos or linux", exit: .usage)
        }
    }
}
