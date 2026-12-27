import Foundation

/// What can go wrong with moving a finished image to or from the Kinhin Pro service.
public enum RecipeImageError: LocalizedError, CategorizedError, Equatable {
    /// This kind of image is never uploaded, and why.
    case notShareable(String)
    /// The runtime has no image of this name.
    case notHere(image: String, build: String)
    /// Apple's software may only be copied to Macs, so an image with it stays here.
    case appleSoftware([String])
    case secretsFound([String])
    /// A layer couldn't be searched, so nothing is known about what it holds.
    case unreadableLayer(String)
    /// The image as the runtime saved it can't be used, and why.
    case unusableArchive(String)
    case tooLarge
    /// The content document breaks a rule of the contract.
    case invalidContent(String)
    /// What was downloaded isn't what the content document names.
    case damaged(String)
    /// A `docker` or `container` command failed.
    case toolFailed(doing: String, output: String)
    /// Parts keep going missing on the server.
    case partsMissing(Int)
    /// The runtime accepted the image, and then has another one.
    case notLoaded(String)

    /// The most findings that are listed.
    private static let shown = 20

    public var errorDescription: String? {
        switch self {
        case .notShareable(let why): return why
        case .notHere(let image, let build):
            return "there is no image \(image) on this machine to upload. Build it with: \(build)"
        case .appleSoftware(let places):
            return "the image holds Apple software, which Apple's license doesn't let you upload, so nothing was "
                + "uploaded:\n" + Self.list(places)
                + "\nSave the recipe without --with-image; another machine can then add its own copy when it builds"
        case .secretsFound(let places):
            return "the image seems to hold secrets, so nothing was uploaded:\n" + Self.list(places)
        case .unreadableLayer(let why): return "kinhin can't check what is in the image, so it isn't uploaded: \(why)"
        case .unusableArchive(let why): return "the image can't be used: \(why)"
        case .tooLarge:
            return "the image is too large: the service takes at most \(RecipeImageContent.maxBlobs) parts and "
                + "\(RecipeImageContent.maxChunks) chunks of 32 MB"
        case .invalidContent(let why): return "this isn't a finished image kinhin can use: \(why)"
        case .damaged(let what):
            return "\(what) doesn't match its SHA-256, so it was changed or damaged on the way. Nothing was loaded; "
                + "try again, and tell the workspace's owner if it happens twice"
        case .toolFailed(let doing, let output): return "\(doing) failed: \(output)"
        case .partsMissing(let count):
            return "the server lost \(count) part(s) of the image while it was being saved. Run the command again"
        case .notLoaded(let why): return "the image was read, but \(why)"
        }
    }

    public var category: ErrorCategory {
        switch self {
        case .toolFailed, .partsMissing, .damaged, .notLoaded: return .runtime
        default: return .other
        }
    }

    private static func list(_ places: [String]) -> String {
        let more = places.count - shown
        return (places.prefix(shown).map { "  \($0)" } + (more > 0 ? ["  and \(more) more"] : []))
            .joined(separator: "\n")
    }
}
