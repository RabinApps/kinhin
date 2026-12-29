import Foundation

/// What can go wrong with image recipes and the Kinhin Pro service that keeps them.
public enum RecipeError: LocalizedError, CategorizedError, Equatable {
    /// The document isn't a recipe this version accepts.
    case invalidDocument(String)
    /// The document isn't the one its SHA-256 names.
    case hashMismatch
    /// The recipe is over the service's size limit.
    case tooLarge(limit: Int)
    /// A recipe, workspace or local name that can't be used, and why.
    case invalidName(String)
    case invalidServer(String)
    case invalidToken(String)
    case notSignedIn(server: String)
    /// Signing in through the browser didn't work out, and why.
    case signInFailed(String)
    /// The server answered with a redirect, which is never followed to another host.
    case redirected(server: String)
    case unreachable(server: String, reason: String)
    /// The server's answer isn't what the contract says.
    case unexpectedAnswer(String)
    case service(RecipeServiceFailure)
    case noWorkspace
    case workspaceRequired([RecipeWorkspace])
    /// The config can't be turned into a recipe.
    case notBuildable(String)
    case secretsFound([RecipeSecretScan.Finding])
    /// A recipe can't be used here. Nothing was written.
    case notUsable(String)
    /// A local file changed between the review and the write. Nothing was written.
    case changedDuringReview(String)

    public var errorDescription: String? {
        switch self {
        case .invalidDocument(let why): return "this isn't a recipe kinhin can use: \(why)"
        case .hashMismatch:
            return "the recipe doesn't match its SHA-256, so it was changed or damaged on the way. Nothing was used; "
                + "try again, and tell the workspace's owner if it happens twice"
        case .tooLarge(let limit):
            return "the recipe is over the \(limit / 1024) KB limit; shorten the setup script"
        case .invalidName(let why), .notBuildable(let why), .notUsable(let why): return why
        case .invalidServer(let why): return "the server address can't be used: \(why)"
        case .invalidToken(let why): return "the token can't be used: \(why)"
        case .signInFailed(let why): return "you are not signed in: \(why)"
        case .notSignedIn(let server):
            return "no Kinhin Pro token is stored for \(server). Run: kinhin recipe login"
                + (server == ProServer.defaultAddress ? "" : " --server \(server)")
        case .redirected(let server):
            return "\(server) redirected the request somewhere else. kinhin doesn't follow it, so your token stays "
                + "with that server. Check the address"
        case .unreachable(let server, let reason): return "couldn't reach \(server): \(reason)"
        case .unexpectedAnswer(let why): return "the server's answer can't be used: \(why)"
        case .service(let failure): return failure.explanation
        case .noWorkspace: return "this token belongs to no workspace, so there is nowhere to keep recipes"
        case .workspaceRequired(let workspaces):
            return "you belong to more than one workspace. Pick one with --workspace ID:\n"
                + workspaces.map { "  \($0.id)  \($0.name.map { "\($0), " } ?? "")\($0.role)" }.joined(separator: "\n")
        case .secretsFound(let findings):
            return "the recipe seems to hold secrets, so it was not saved:\n"
                + findings.map { "  \($0.description)" }.joined(separator: "\n")
        case .changedDuringReview(let what):
            return "\(what) changed while you were reading the recipe, so nothing was written. Run the command again"
        }
    }

    public var category: ErrorCategory {
        switch self {
        case .notSignedIn, .signInFailed, .invalidToken: return .auth
        case .service(let failure): return failure.code == .unauthenticated ? .auth : .runtime
        case .redirected, .unreachable, .unexpectedAnswer, .hashMismatch: return .runtime
        case .notBuildable, .changedDuringReview: return .config
        case .invalidDocument, .tooLarge, .invalidName, .invalidServer, .noWorkspace, .workspaceRequired,
            .secretsFound, .notUsable:
            return .other
        }
    }
}
