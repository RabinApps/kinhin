/// Which image of a config a recipe describes.
public enum RecipeSource: Sendable, Equatable {
    /// The primary Tart image (`tart.image`).
    case tartPrimary
    /// The `images:` entry of this name.
    case tartImage(String)
    /// The `container:` section's own image, or a named pool's.
    case container(pool: String?)
    case docker
}
