import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The recipe routes of the Kinhin Pro service (`Tests/ProContract/README.md` has the contract). The token goes only to
/// `server`: a redirect to another host, port or scheme is refused, and reported.
public struct RecipeClient: Sendable {
    /// The most an answer may hold. The largest honest one is a document at its limit, written as a JSON string.
    static let maxResponseBytes = 2 * 1_048_576
    /// The most a request body may hold.
    static let maxRequestBytes = 600_000

    public let server: ProServer
    private let token: String
    private let session: URLSession
    /// For chunks of images, which take far longer than any other request.
    private let chunkSession: URLSession
    private let retryDelay: TimeInterval

    public init(server: ProServer, token: String) throws {
        try self.init(
            server: server, token: token, session: Self.sharedSession, chunkSession: Self.sharedChunkSession)
    }

    init(
        server: ProServer, token: String, session: URLSession, chunkSession: URLSession? = nil,
        retryDelay: TimeInterval = 1
    ) throws {
        try Self.validate(token: token)
        LogRedactor.registerSecret(token)
        self.server = server
        self.token = token
        self.session = session
        self.chunkSession = chunkSession ?? session
        self.retryDelay = retryDelay
    }

    private static let sharedSession = makeSession()
    /// An hour for 32 MB is a connection of 75 kbit/s; five minutes without a byte is a dead one.
    private static let sharedChunkSession = ForgeHTTP.makeSession(requestTimeout: 300, resourceTimeout: 3600)

    static func makeSession(protocolClasses: [AnyClass]? = nil) -> URLSession {
        ForgeHTTP.makeSession(requestTimeout: 30, resourceTimeout: 60, protocolClasses: protocolClasses)
    }

    /// A token goes into a header as it is, so it must be one line of visible ASCII.
    static func validate(token: String) throws {
        guard !token.isEmpty else { throw RecipeError.invalidToken("it is empty") }
        guard token.utf8.count <= 4096, token.utf8.allSatisfy({ (0x21...0x7E).contains($0) }) else {
            throw RecipeError.invalidToken("it has spaces, line breaks or other characters no token has")
        }
    }

    // MARK: - Routes

    /// Who the token belongs to, and their workspaces.
    public func account() async throws -> RecipeAccount {
        try decode(RecipeAccount.self, from: await send("GET", ["me"]))
    }

    /// The recipes of a workspace, by name.
    public func recipes(in workspace: String) async throws -> [RecipeSummary] {
        struct Answer: Decodable { let recipes: [RecipeSummary] }
        return try decode(Answer.self, from: await send("GET", recipePath(workspace))).recipes
    }

    /// Saves `recipe` as the version after `parent` (0 for a new recipe). Saving what is already the latest version
    /// makes no new one; `isNew` tells which happened.
    public func save(_ recipe: Recipe, name: String, parent: Int, in workspace: String) async throws -> (
        version: RecipeVersion, isNew: Bool
    ) {
        struct Request: Encodable {
            let document: String
            let sha256: String
            let parent: Int
        }
        struct Answer: Decodable { let version: RecipeVersion }
        let document = try RecipeDocument(recipe)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let body = try encoder.encode(Request(document: document.text, sha256: document.sha256, parent: parent))
        guard body.count <= Self.maxRequestBytes else { throw RecipeError.tooLarge(limit: RecipeDocument.maxBytes) }
        let answer = try await send("POST", recipePath(workspace, name) + ["versions"], body: body)
        let version = try decode(Answer.self, from: answer).version
        try check(version, isFor: name)
        guard version.sha256 == document.sha256 else {
            throw RecipeError.unexpectedAnswer("it confirms another recipe than the one that was sent")
        }
        return (version, answer.status == 201)
    }

    /// The versions the service keeps, newest first.
    public func versions(of name: String, in workspace: String) async throws -> [RecipeVersion] {
        struct Answer: Decodable { let versions: [RecipeVersion] }
        return try decode(
            Answer.self, from: await send("GET", recipePath(workspace, name) + ["versions"])
        ).versions
    }

    /// Downloads one version (the latest without `version`), checks it against its hash, and reads it.
    public func download(_ name: String, version: Int? = nil, in workspace: String) async throws -> RecipeDownload {
        struct Answer: Decodable {
            let version: RecipeVersion
            let document: String
        }
        let path = try recipePath(workspace, name) + ["versions", version.map(String.init) ?? "latest"]
        let answer = try decode(Answer.self, from: await send("GET", path))
        try check(answer.version, isFor: name)
        if let version, answer.version.version != version {
            throw RecipeError.unexpectedAnswer("it holds version \(answer.version.version), not \(version)")
        }
        let recipe = try RecipeDocument.read(answer.document, sha256: answer.version.sha256)
        return RecipeDownload(version: answer.version, document: answer.document, recipe: recipe)
    }

    /// Deletes a recipe with every version of it.
    public func delete(_ name: String, in workspace: String) async throws {
        _ = try await send("DELETE", recipePath(workspace, name))
    }

    /// The last things that happened to the workspace's recipes, newest first.
    public func activity(in workspace: String) async throws -> [RecipeEvent] {
        struct Answer: Decodable { let events: [RecipeEvent] }
        try RecipeName.validateWorkspace(workspace)
        return try decode(Answer.self, from: await send("GET", ["workspaces", workspace, "activity"])).events
    }

    // MARK: - Requests

    /// `workspaces/ID/recipes[/NAME]`. Both parts are checked, so neither can change which route is called.
    func recipePath(_ workspace: String, _ name: String? = nil) throws -> [String] {
        try RecipeName.validateWorkspace(workspace)
        if let name { try RecipeName.validate(name) }
        return ["workspaces", workspace, "recipes"] + (name.map { [$0] } ?? [])
    }

    struct Answer {
        let status: Int
        let body: Data
    }

    /// `isChunk`: what goes up or comes down is a chunk of an image, not JSON.
    func send(_ method: String, _ path: [String], body: Data? = nil, isChunk: Bool = false) async throws -> Answer {
        var url = server.url
        for part in ["api", "images", "v1"] + path { url.appendPathComponent(part) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(isChunk ? "*/*" : "application/json", forHTTPHeaderField: "Accept")
        request.setValue(ForgeHTTP.userAgent, forHTTPHeaderField: "User-Agent")
        if let body {
            request.httpBody = body
            request.setValue(
                isChunk ? "application/octet-stream" : "application/json", forHTTPHeaderField: "Content-Type")
        }
        // An image has up to a thousand chunks, so one bad moment of the server must not end the transfer.
        return try await withTransientRetry(
            retries: isChunk ? 3 : 0, baseDelay: retryDelay,
            isTransient: {
                guard case RecipeError.service(let failure) = $0 else { return false }
                return ForgeHTTP.isTransientStatus(failure.status)
            }
        ) {
            let (data, response) = try await transfer(request, isChunk: isChunk)
            guard let http = response as? HTTPURLResponse else {
                throw RecipeError.unexpectedAnswer("it isn't an HTTP answer")
            }
            switch http.statusCode {
            case 200..<300: return Answer(status: http.statusCode, body: data)
            case 300..<400: throw RecipeError.redirected(server: server.origin)
            default: throw RecipeError.service(RecipeServiceFailure(status: http.statusCode, body: data))
            }
        }
    }

    private func transfer(_ request: URLRequest, isChunk: Bool) async throws -> (Data, URLResponse) {
        do {
            // Every request is safe to repeat, a save included: the same document again is the same version. Except a
            // delete, which would take a recipe someone saved in between.
            let retries = request.httpMethod == "DELETE" ? 0 : 2
            return try await withTransientRetry(
                retries: retries, baseDelay: retryDelay, isTransient: ForgeHTTP.isTransientNetworkError
            ) {
                try await (isChunk ? chunkSession : session).boundedData(
                    for: request, maxBytes: isChunk ? RecipeImageContent.chunkBytes : Self.maxResponseBytes)
            }
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw RecipeError.unreachable(server: server.origin, reason: error.localizedDescription)
        }
    }

    func decode<T: Decodable>(_ type: T.Type, from answer: Answer) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: answer.body)
        } catch {
            throw RecipeError.unexpectedAnswer("it isn't what this version of kinhin expects. Update kinhin")
        }
    }

    /// A version for another recipe than the one asked for is refused: its hash would fit, and the wrong code would run.
    func check(_ version: RecipeVersion, isFor name: String) throws {
        guard version.name.lowercased() == name.lowercased(), version.version > 0 else {
            throw RecipeError.unexpectedAnswer("it is about another recipe than '\(name)'")
        }
    }
}
