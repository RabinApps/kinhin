import Foundation

// What the service answers. Decoding ignores fields this version doesn't know. Times stay the text the server sent
// (ISO 8601 in UTC); `RecipeTime` words them for people.

/// Who a token belongs to, and where it can be used.
public struct RecipeAccount: Decodable, Sendable, Equatable {
    public struct Caller: Decodable, Sendable, Equatable {
        /// `user` or `machine`.
        public let kind: String
        public let id: String
        public let name: String
    }
    public let caller: Caller
    public let workspaces: [RecipeWorkspace]
}

public struct RecipeWorkspace: Codable, Sendable, Equatable {
    public let id: String
    public let role: String
    public let name: String?
}

/// One recipe in a workspace's list.
public struct RecipeSummary: Codable, Sendable, Equatable {
    public let name: String
    public let runtime: String
    public let guest: String
    public let base: Recipe.Base
    public let latestVersion: Int
    public let sha256: String
    public let updatedAt: String
    public let updatedBy: String
    /// The latest version's finished image, when it has one.
    public let image: RecipeImage?
}

/// One saved version of a recipe.
public struct RecipeVersion: Codable, Sendable, Equatable {
    public let name: String
    public let version: Int
    public let sha256: String
    public let createdAt: String
    public let createdBy: String
    /// The finished image built from this version, when it has one.
    public let image: RecipeImage?
}

/// Something that happened to a workspace's recipes.
public struct RecipeEvent: Codable, Sendable, Equatable {
    public let at: String
    /// `saved`, `read` or `deleted`, or the same about a finished image: `image-saved` and so on.
    public let action: String
    public let recipe: String
    /// nil for `deleted`.
    public let version: Int?
    public let by: String
}

/// A downloaded recipe: checked against its hash, and read.
public struct RecipeDownload: Sendable, Equatable {
    public let version: RecipeVersion
    /// The document exactly as it was stored.
    public let document: String
    public let recipe: Recipe
}
