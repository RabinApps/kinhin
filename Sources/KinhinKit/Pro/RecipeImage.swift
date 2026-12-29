import Foundation

/// The finished image of a recipe's version, as the service describes it.
public struct RecipeImage: Codable, Sendable, Equatable {
    public let platform: String
    /// The bytes stored for it.
    public let size: Int64
    /// The hash of its content document.
    public let sha256: String
    public let createdAt: String
    public let createdBy: String
}

/// How much of a workspace's storage its images take.
public struct RecipeStorageUsage: Codable, Sendable, Equatable {
    public let usedBytes: Int64
    public let limitBytes: Int64
}

/// A finished image that can be downloaded: checked against its hash, and read.
struct RecipeImageAnswer: Sendable, Equatable {
    let version: RecipeVersion
    let image: RecipeImage
    let content: RecipeImageContent
}

/// How far moving an image has come.
public enum RecipeImageProgress: Sendable, Equatable {
    /// The runtime is writing the image to a file.
    case exporting(String)
    /// The layers are searched for what must not be uploaded.
    case checking(layer: Int, of: Int)
    /// Bytes sent so far. What the service already has counts as sent.
    case uploading(done: Int64, of: Int64)
    case downloading(done: Int64, of: Int64)
    /// The runtime is reading the image.
    case loading(String)
}

/// Told about progress as it happens.
public typealias RecipeImageProgressHandler = (RecipeImageProgress) -> Void
