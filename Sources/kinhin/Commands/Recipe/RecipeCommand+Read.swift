import Foundation
import KinhinKit

// MARK: - kinhin recipe list, show and delete

extension RecipeCommand {
    private struct ListDocument: Encodable {
        let workspace: String
        let recipes: [RecipeSummary]
    }

    private struct VersionsDocument: Encodable {
        let workspace: String
        let versions: [RecipeVersion]
    }

    private struct ShowDocument: Encodable {
        let workspace: String
        let version: RecipeVersion
        let recipe: Recipe
    }

    func list(_ args: [String]) async throws {
        guard Self.operands(args, of: "list").isEmpty else {
            throw CLIError("recipe list takes no name; see one with: kinhin recipe show NAME", exit: .usage)
        }
        let session = try session(args)
        let workspace = try await session.workspace(named: flag("--workspace", in: args))
        let recipes = try await session.client.recipes(in: workspace)
        if hasFlag("--json", in: args) { return try json(ListDocument(workspace: workspace, recipes: recipes)) }
        guard !recipes.isEmpty else {
            return out("no recipes yet. Save one with: kinhin recipe save NAME")
        }
        let rows = recipes.map { recipe in
            [
                recipe.name, "v\(recipe.latestVersion)", "\(recipe.runtime)/\(recipe.guest)", recipe.base.reference,
                recipe.image.map { RecipeText.size($0.size) } ?? "-", RecipeText.time(recipe.updatedAt),
                recipe.updatedBy,
            ].map(VisibleText.render)
        }
        for line in RecipeText.table([["NAME", "LATEST", "KIND", "BASE", "IMAGE", "SAVED", "BY"]] + rows) { out(line) }
    }

    func show(_ args: [String]) async throws {
        let name = try name(in: args, for: "show")
        let version = try Self.version(in: args)
        let listsVersions = hasFlag("--versions", in: args)
        if listsVersions, version != nil {
            throw CLIError("--versions lists them all; leave --version out", exit: .usage)
        }
        let session = try session(args)
        let workspace = try await session.workspace(named: flag("--workspace", in: args))
        if listsVersions {
            let versions = try await session.client.versions(of: name, in: workspace)
            if hasFlag("--json", in: args) {
                return try json(VersionsDocument(workspace: workspace, versions: versions))
            }
            let rows = versions.map {
                [
                    "v\($0.version)", $0.image.map { RecipeText.size($0.size) } ?? "-", RecipeText.time($0.createdAt),
                    VisibleText.render($0.createdBy),
                ]
            }
            for line in RecipeText.table([["VERSION", "IMAGE", "SAVED", "BY"]] + rows) { out(line) }
            return
        }
        let download = try await session.client.download(name, version: version, in: workspace)
        // Whoever has seen a version may save the next one.
        history.record(download.version.version, of: name, workspace: workspace, server: session.server)
        if hasFlag("--json", in: args) {
            return try json(ShowDocument(workspace: workspace, version: download.version, recipe: download.recipe))
        }
        for line in Self.heading(download.version) { out(line) }
        if let image = download.version.image { out("image:      \(RecipeText.image(image))") }
        for line in RecipeText.full(download.recipe) { out(line) }
    }

    static func heading(_ version: RecipeVersion) -> [String] {
        [
            "\(VisibleText.render(version.name)), version \(version.version), saved by "
                + "\(VisibleText.render(version.createdBy)) on \(RecipeText.time(version.createdAt))"
        ]
    }

    func delete(_ args: [String]) async throws {
        let name = try name(in: args, for: "delete")
        if hasFlag("--image", in: args) { return try await deleteImage(of: name, args: args) }
        if flag("--version", in: args) != nil {
            throw CLIError(
                "a single version of a recipe can't be deleted; --version goes with --image", exit: .usage)
        }
        let session = try session(args)
        let workspace = try await session.workspace(named: flag("--workspace", in: args))
        guard
            try confirm(
                "Delete '\(name)' with every version and finished image of it, for everybody in the workspace?",
                args: args,
                action: "deleted")
        else {
            return out("nothing was deleted")
        }
        try await session.client.delete(name, in: workspace)
        history.forget(name, workspace: workspace, server: session.server)
        out("deleted '\(name)'. Images already built from it stay")
    }
}
