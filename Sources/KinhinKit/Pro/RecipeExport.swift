import Foundation

/// Makes a recipe from this machine's config and what its images were baked from.
public struct RecipeExport {
    private let builder: RecipeBuilder
    private let store: BakedImageStore

    public init(config: KinhinConfig, stateDirectory: URL = Paths.stateDirectory) {
        let store = BakedImageStore(directory: stateDirectory)
        self.store = store
        builder = RecipeBuilder(config: config, record: { store.record(for: $0) })
    }

    /// The recipe for one image, and what the person saving it should know. `guest` settles what a Tart base runs when its
    /// name doesn't say.
    public func recipe(from source: RecipeSource, guest: GuestOS? = nil) throws -> (recipe: Recipe, notes: [String]) {
        let result = try builder.build(source, guest: guest)
        return (result.recipe, result.notes)
    }

    /// The finished image that belongs to a recipe on this machine.
    public struct LocalImage: Sendable, Equatable {
        public let name: String
        /// The arguments of the `kinhin` command that builds it.
        public let prepareArguments: [String]
        /// What speaks against it being built from this recipe, if anything.
        public let doubt: String?
    }

    /// The image `source` names, for a `recipe` made from the same source.
    public func localImage(for source: RecipeSource, recipe: Recipe) throws -> LocalImage {
        let config = builder.config
        let name: String?
        let key: (String) -> String
        var arguments = ["image", "prepare"]
        switch source {
        case .tartPrimary, .tartImage:
            try RecipeImageExporter.check(recipe)
            name = nil
            key = { $0 }
        case .container(let pool):
            name =
                pool.map { wanted in config.container?.pools.first { $0.name == wanted }?.image }
                ?? config.container?.image
            key = ImageUpdateKey.container
            arguments += ["--container"] + (pool.map { ["--pool", $0] } ?? [])
        case .docker:
            name = config.docker?.image
            key = ImageUpdateKey.docker
            arguments.append("--docker")
        }
        guard let name else { throw RecipeError.notBuildable("the config names no image for this recipe") }
        let baked = store.record(for: key(name))
        let doubt =
            baked != nil && baked?.toolchains ?? [] != recipe.toolchains?.entries ?? []
            ? "\(name) was built with other toolchains than the config lists now, so it isn't what the recipe "
                + "describes. Build it again with: kinhin \(arguments.joined(separator: " "))"
            : nil
        return LocalImage(name: name, prepareArguments: arguments, doubt: doubt)
    }
}
