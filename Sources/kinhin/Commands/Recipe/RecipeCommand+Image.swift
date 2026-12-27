import Foundation
import KinhinKit

// MARK: - Finished images

extension RecipeCommand {
    /// Prints how far a transfer is, a line for every tenth of it. Nothing with `--json`, whose output is one document.
    private func progress(_ args: [String]) -> RecipeImageProgressHandler {
        guard !hasFlag("--json", in: args) else { return { _ in } }
        var tenth: Int64 = -1
        func transfer(_ word: String, _ done: Int64, _ total: Int64) {
            let now = total > 0 ? done * 10 / total : 10
            guard now > tenth else { return }
            tenth = now
            out("\(word): \(now * 10)% of \(RecipeText.size(total))")
        }
        return { step in
            switch step {
            case .exporting(let image): out("reading the image \(image)")
            case .checking(let layer, let count): if layer == 1 { out("checking what is in its \(count) layer(s)") }
            case .uploading(let done, let total): transfer("uploaded", done, total)
            case .downloading(let done, let total): transfer("downloaded", done, total)
            case .loading(let image): out("loading the image \(image)")
            }
        }
    }

    // MARK: - Upload

    /// Checks the local image `source` names, and then runs `save`, which saves the recipe, and uploads the image for the
    /// version that made. An image that must not leave this machine stops both.
    func uploadImage(
        of source: RecipeSource, recipe: Recipe, export: RecipeExport, session: RecipeSession, workspace: String,
        args: [String], save: () async throws -> RecipeVersion
    ) async throws -> RecipeImage {
        let local = try export.localImage(for: source, recipe: recipe)
        if let doubt = local.doubt { note(doubt) }
        let exporter = RecipeImageExporter(client: session.client, shell: shell, stateDirectory: stateDirectory)
        let progress = progress(args)
        do {
            return try await exporter.prepare(
                local.name, of: recipe, build: "kinhin " + local.prepareArguments.joined(separator: " "),
                allowSecrets: hasFlag("--allow-secrets", in: args), progress: progress
            ) { prepared in
                for secret in prepared.allowedSecrets { note("uploading a likely secret, as you asked: \(secret)") }
                let version = try await save()
                do {
                    return try await exporter.upload(
                        prepared, as: version.name, version: version.version, in: workspace, progress: progress
                    ).image
                } catch let error where !(error is CancellationError) {
                    throw try await uploadFailure(error, version: version, session: session, workspace: workspace)
                }
            }
        } catch let error as RecipeImageError {
            guard case .secretsFound = error else { throw error }
            throw CLIError(
                error.localizedDescription
                    + "\nBuild the image without them: a file that a later step deletes is still in the image. If these "
                    + "are none, add --allow-secrets")
        }
    }

    /// The recipe is saved by now, which the message has to say.
    private func uploadFailure(
        _ error: Error, version: RecipeVersion, session: RecipeSession, workspace: String
    ) async throws -> CLIError {
        var message =
            "the recipe is saved as version \(version.version) of '\(VisibleText.render(version.name))', but its image "
            + "isn't uploaded: \(error.localizedDescription)"
        if case RecipeError.service(let failure) = error, failure.code == .storageFull {
            // Only a detail of the message: without it the message still says what to do.
            if let usage = try? await session.client.usage(in: workspace) {
                message += "\nIt uses \(RecipeText.size(usage.usedBytes)) of \(RecipeText.size(usage.limitBytes))."
            }
            message += "\nSee which recipes have an image with: kinhin recipe list"
        }
        return CLIError(
            message + "\nRun the same command again to go on; what was sent is not sent twice", exit: .runtime)
    }

    // MARK: - Download

    /// What downloading the finished image would do here. nil when the config can't run it yet.
    func downloadPlan(
        _ download: RecipeDownload, install: RecipeInstallPlan, session: RecipeSession, workspace: String
    ) async throws -> RecipeImageImporter.Plan? {
        let name = VisibleText.render(download.version.name)
        guard let image = install.imageName else {
            throw CLIError("a Tart image is never uploaded, so there is none to download. Use --build", exit: .usage)
        }
        if case .byHand = install.config { return nil }
        do {
            return try await importer(session).plan(download, as: image, in: workspace)
        } catch RecipeError.service(let failure) where failure.code == .notFound {
            throw CLIError(
                "version \(download.version.version) of '\(name)' has no finished image. Build it here with --build, or "
                    + "upload one where it is built: kinhin recipe save \(name) --with-image", exit: .runtime)
        }
    }

    func downloadImage(
        _ plan: RecipeImageImporter.Plan, session: RecipeSession, workspace: String, args: [String]
    ) async throws {
        try await importer(session).apply(plan, in: workspace, progress: progress(args))
    }

    private func importer(_ session: RecipeSession) -> RecipeImageImporter {
        RecipeImageImporter(client: session.client, shell: shell, stateDirectory: stateDirectory)
    }

    static func effect(of plan: RecipeImageImporter.Plan) -> String {
        let image = RecipeText.image(plan.image)
        switch plan.change {
        case .add: return "  adds      the image \(plan.localName): \(image)"
        case .replace: return "  REPLACES  the image \(plan.localName) with the finished one: \(image)"
        case .none: return "  keeps     the image \(plan.localName), which is the finished one already"
        }
    }

    // MARK: - Delete

    func deleteImage(of name: String, args: [String]) async throws {
        let wanted = try Self.version(in: args)
        let session = try session(args)
        let workspace = try await session.workspace(named: flag("--workspace", in: args))
        let versions = try await session.client.versions(of: name, in: workspace)
        let latest = versions.max { $0.version < $1.version }
        guard let version = wanted.map({ number in versions.first { $0.version == number } }) ?? latest else {
            throw CLIError("'\(name)' has no version \(wanted ?? 0). See: kinhin recipe show \(name) --versions")
        }
        guard let image = version.image else {
            throw CLIError(
                "version \(version.version) of '\(name)' has no finished image. See which versions do with: kinhin "
                    + "recipe show \(name) --versions")
        }
        guard
            try confirm(
                "Delete the finished image of '\(name)', version \(version.version) (\(RecipeText.size(image.size))), "
                    + "for everybody in the workspace?", args: args, action: "deleted")
        else {
            return out("nothing was deleted")
        }
        try await session.client.deleteImage(of: name, version: version.version, in: workspace)
        out("deleted the finished image of '\(name)', version \(version.version). The recipe stays")
    }
}
