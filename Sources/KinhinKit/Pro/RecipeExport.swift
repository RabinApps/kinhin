import Foundation

/// Makes a recipe from this machine's config and what its images were baked from.
public struct RecipeExport {
    private let builder: RecipeBuilder

    public init(config: KinhinConfig, stateDirectory: URL = Paths.stateDirectory) {
        let store = BakedImageStore(directory: stateDirectory)
        builder = RecipeBuilder(config: config, record: { store.record(for: $0) })
    }

    /// The recipe for one image, and what the person saving it should know. `guest` settles what a Tart base runs when its
    /// name doesn't say.
    public func recipe(from source: RecipeSource, guest: GuestOS? = nil) throws -> (recipe: Recipe, notes: [String]) {
        let result = try builder.build(source, guest: guest)
        return (result.recipe, result.notes)
    }
}
