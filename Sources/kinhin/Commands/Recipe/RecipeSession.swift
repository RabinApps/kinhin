import Foundation
import KinhinKit

/// The server a recipe command talks to, and the token for it.
struct RecipeSession {
    /// Holds a token for scripts and CI, instead of a stored one.
    static let tokenVariable = "KINHIN_PRO_TOKEN"

    let client: RecipeClient
    var server: ProServer { client.server }

    /// Where a stored token is looked up; tests bring their own.
    struct Tokens {
        var load: (ProServer) throws -> String? = { try KeychainTokenStore.loadProToken(for: $0) }
        var save: (String, ProServer) throws -> Void = { try KeychainTokenStore.saveProToken($0, for: $1) }
        var delete: (ProServer) throws -> Bool = { try KeychainTokenStore.deleteProToken(for: $0) }
    }

    /// The token to send to `server`: the variable's, where that may go, else the one stored for exactly this server.
    static func token(
        for server: ProServer, environment: [String: String], tokens: Tokens
    ) throws -> String {
        // The variable doesn't say which server its token is for, so it isn't handed to one that was typed: a mistyped or
        // malicious --server would collect it.
        if server.takesUnboundToken, let value = environmentToken(environment) { return value }
        if let stored = try tokens.load(server) { return stored }
        throw RecipeError.notSignedIn(server: server.origin)
    }

    static func environmentToken(_ environment: [String: String]) -> String? {
        let value = environment[tokenVariable]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    /// The workspace to use: the one named, else the only one there is.
    func workspace(named id: String?) async throws -> String {
        if let id { return id }
        let workspaces = try await client.account().workspaces
        guard let first = workspaces.first else { throw RecipeError.noWorkspace }
        guard workspaces.count == 1 else { throw RecipeError.workspaceRequired(workspaces) }
        return first.id
    }
}
