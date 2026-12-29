import Foundation
import Synchronization

@testable import KinhinKit

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The recipe service in memory, behind `StubProtocol`: it keeps versions, never reuses a number, and refuses a save whose
/// `parent` isn't the latest. `FakeRecipeServiceContractTests` holds its answers against the contract's fixtures.
final class FakeRecipeService: Sendable {
    struct Request: Sendable {
        let method: String
        let path: String
        let authorization: String?
    }

    private struct Version {
        let number: Int
        let document: String
        let sha256: String
        /// The content document of its finished image.
        var content: String?
    }

    private struct Stored {
        var name: String
        var versions: [Version]
        var last: Int
    }

    private struct State {
        var recipes: [String: Stored] = [:]
        var requests: [Request] = []
        var chunks: [String: Data] = [:]
        var limit = 21_474_836_480
        /// Chunks that are lost when an image is put, once.
        var losing: Set<String> = []
        /// Answers to give before the real ones, for requests for chunks.
        var chunkFailures: [(Int, String)] = []
        var workspaces: [[String: String]]
    }

    static let workspace = "0b6f1f0e-8a55-4c6e-9d0a-0d8f5b1f2a11"
    private static let time = "2026-12-27T21:00:00.000Z"
    private let state: Mutex<State>

    init(workspaces: [[String: String]] = [["id": FakeRecipeService.workspace, "role": "owner", "name": "Acme"]]) {
        state = Mutex(State(workspaces: workspaces))
    }

    var requests: [Request] { state.withLock { $0.requests } }

    /// The stored chunks, by name.
    var chunks: [String: Data] {
        get { state.withLock { $0.chunks } }
        set { state.withLock { $0.chunks = newValue } }
    }

    /// The bytes a workspace may store.
    func limit(_ bytes: Int) { state.withLock { $0.limit = bytes } }

    /// Every chunk stored now is gone by the time an image that names it is put.
    func loseChunksOnce() { state.withLock { $0.losing = Set($0.chunks.keys) } }

    /// The next requests for chunks fail like this.
    func failChunks(_ failures: [(Int, String)]) { state.withLock { $0.chunkFailures = failures } }

    /// The content document of a version's finished image.
    func content(_ name: String, version: Int) -> String? {
        state.withLock { $0.recipes[name.lowercased()]?.versions.first { $0.number == version }?.content }
    }

    /// Puts a content document without the checks of the real service, as a broken or hostile one could.
    func setContent(_ content: String, _ name: String, version: Int) {
        state.withLock { state in
            guard let index = state.recipes[name.lowercased()]?.versions.firstIndex(where: { $0.number == version })
            else { return }
            state.recipes[name.lowercased()]?.versions[index].content = content
        }
    }

    /// A client whose requests come here.
    func client(_ server: ProServer, _ token: String = "test-token-123456") throws -> RecipeClient {
        StubProtocol.handler = { [self] in answer($0) }
        return try RecipeClient(
            server: server, token: token, session: RecipeClient.makeSession(protocolClasses: [StubProtocol.self]),
            retryDelay: 0)
    }

    /// Saves as somebody else would, whatever the latest version is.
    func put(_ name: String, document: String) {
        state.withLock { _ = Self.append(name, document, RecipeDocument.sha256(of: document), to: &$0) }
    }

    func document(_ name: String) -> String? {
        state.withLock { $0.recipes[name.lowercased()]?.versions.last?.document }
    }

    // MARK: - Routes

    func answer(_ request: URLRequest) -> (Int, Data, [String: String]) {
        let path = request.url?.path ?? ""
        let method = request.httpMethod ?? "GET"
        let body = Self.body(of: request)
        return state.withLock { state in
            state.requests.append(
                Request(method: method, path: path, authorization: request.value(forHTTPHeaderField: "Authorization")))
            let parts = path.split(separator: "/").map(String.init)
            guard parts.starts(with: ["api", "images", "v1"]) else { return Self.failure(404, "NOT_FOUND") }
            let route = Array(parts.dropFirst(3))
            if route == ["me"] {
                return Self.json(
                    200,
                    ["caller": ["kind": "user", "id": "usr_1", "name": "Sam"], "workspaces": state.workspaces])
            }
            guard route.count >= 3, route[0] == "workspaces",
                state.workspaces.contains(where: { $0["id"] == route[1] })
            else { return Self.failure(404, "NOT_FOUND") }
            if route[2] != "recipes" { return Self.storage(method, Array(route.dropFirst(2)), body, &state) }
            return Self.recipes(method, Array(route.dropFirst(3)), body, &state)
        }
    }

    private static func recipes(
        _ method: String, _ rest: [String], _ body: Data, _ state: inout State
    ) -> (Int, Data, [String: String]) {
        guard let name = rest.first else {
            let list = state.recipes.values.filter { !$0.versions.isEmpty }.sorted { $0.name < $1.name }
            return json(200, ["recipes": list.map { summary($0, state) }])
        }
        let key = name.lowercased()
        if method == "POST", rest.count == 2 { return save(name, body, &state) }
        guard let stored = state.recipes[key], let latest = stored.versions.last else {
            return failure(404, "NOT_FOUND")
        }
        if method == "DELETE", rest.count == 1 {
            state.recipes[key]?.versions = []
            return (204, Data(), [:])
        }
        if rest.count == 2 {
            return json(
                200, ["versions": stored.versions.reversed().map { version(stored.name, $0, state) }])
        }
        let wanted = rest[2] == "latest" ? latest.number : Int(rest[2])
        guard let found = stored.versions.first(where: { $0.number == wanted }) else {
            return failure(404, "NOT_FOUND")
        }
        if rest.count == 4, rest[3] == "image" { return image(method, stored.name, found, body, &state) }
        return json(200, ["version": version(stored.name, found, state), "document": found.document])
    }

    private static func save(_ name: String, _ body: Data, _ state: inout State) -> (Int, Data, [String: String]) {
        guard let request = object(body), let document = request["document"] as? String,
            let hash = request["sha256"] as? String, let parent = request["parent"] as? Int
        else { return failure(400, "INVALID_REQUEST") }
        guard RecipeDocument.sha256(of: document) == hash else { return failure(400, "HASH_MISMATCH") }
        let latest = state.recipes[name.lowercased()]?.versions.last
        if let latest, latest.sha256 == hash {
            return json(200, ["version": version(name, latest, state)])
        }
        guard (latest?.number ?? 0) == parent else {
            return failure(409, "VERSION_CONFLICT", details: ["latestVersion": latest?.number ?? 0])
        }
        let saved = append(name, document, hash, to: &state)
        return json(201, ["version": version(name, saved, state)])
    }

    private static func append(_ name: String, _ document: String, _ hash: String, to state: inout State) -> Version {
        var stored = state.recipes[name.lowercased()] ?? Stored(name: name, versions: [], last: 0)
        stored.last += 1
        let version = Version(number: stored.last, document: document, sha256: hash)
        stored.versions.append(version)
        state.recipes[name.lowercased()] = stored
        return version
    }

    // MARK: - Finished images

    private static func storage(
        _ method: String, _ rest: [String], _ body: Data, _ state: inout State
    ) -> (Int, Data, [String: String]) {
        let used = state.chunks.values.reduce(0) { $0 + $1.count }
        if rest == ["usage"] { return json(200, ["usedBytes": used, "limitBytes": state.limit]) }
        guard rest.count == 2, rest[0] == "chunks" else { return failure(404, "NOT_FOUND") }
        if method == "POST" {
            guard let names = object(body)?["chunks"] as? [String], names.count <= 1000 else {
                return failure(400, "INVALID_REQUEST")
            }
            return json(200, ["missing": names.filter { state.chunks[$0] == nil }])
        }
        if !state.chunkFailures.isEmpty {
            let (status, code) = state.chunkFailures.removeFirst()
            return failure(status, code)
        }
        if method == "GET" {
            guard let chunk = state.chunks[rest[1]] else { return failure(404, "NOT_FOUND") }
            return (200, chunk, ["Content-Type": "application/octet-stream"])
        }
        guard RecipeClient.sha256(of: body) == rest[1] else { return failure(400, "HASH_MISMATCH") }
        guard used + body.count <= state.limit else { return failure(409, "STORAGE_FULL") }
        state.chunks[rest[1]] = body
        return (204, Data(), [:])
    }

    private static func image(
        _ method: String, _ name: String, _ version: Version, _ body: Data, _ state: inout State
    ) -> (Int, Data, [String: String]) {
        let index = version.number - (state.recipes[name.lowercased()]?.versions.first?.number ?? 1)
        switch method {
        case "GET":
            guard let content = version.content else { return failure(404, "NOT_FOUND") }
            return json(
                200,
                ["version": self.version(name, version, state), "image": image(content, state), "content": content])
        case "DELETE":
            state.recipes[name.lowercased()]?.versions[index].content = nil
            return (204, Data(), [:])
        default:
            guard let request = object(body), let text = request["content"] as? String,
                let hash = request["sha256"] as? String
            else { return failure(400, "INVALID_REQUEST") }
            for name in state.losing { state.chunks[name] = nil }
            state.losing = []
            // The client's own reader has the contract's rules, and is held to them by the fixtures.
            guard let content = try? RecipeImageContent.read(text, sha256: hash),
                object(Data(version.document.utf8))?["platform"] as? String ?? content.platform.rawValue
                    == content.platform.rawValue
            else { return failure(422, "INVALID_IMAGE") }
            let missing = Set(content.blobs.flatMap(\.chunks)).filter { state.chunks[$0] == nil }.sorted()
            guard missing.isEmpty else { return failure(409, "MISSING_CHUNKS", details: ["missing": missing]) }
            state.recipes[name.lowercased()]?.versions[index].content = text
            return json(version.content == text ? 200 : 201, ["image": image(text, state)])
        }
    }

    private static func image(_ content: String, _ state: State) -> [String: Any] {
        let hash = RecipeDocument.sha256(of: content)
        let object = object(Data(content.utf8)) ?? [:]
        let chunks = (object["blobs"] as? [[String: Any]] ?? []).flatMap { $0["chunks"] as? [String] ?? [] }
        return [
            "platform": object["platform"] ?? "", "size": Set(chunks).reduce(0) { $0 + (state.chunks[$1]?.count ?? 0) },
            "sha256": hash, "createdAt": time, "createdBy": "Sam",
        ]
    }

    // MARK: - Answers

    private static func version(_ name: String, _ version: Version, _ state: State) -> [String: Any] {
        var answer: [String: Any] = [
            "name": name, "version": version.number, "sha256": version.sha256, "createdAt": time, "createdBy": "Sam",
        ]
        answer["image"] = version.content.map { image($0, state) }
        return answer
    }

    private static func summary(_ stored: Stored, _ state: State) -> [String: Any] {
        let latest = stored.versions[stored.versions.count - 1]
        let recipe = object(Data(latest.document.utf8)) ?? [:]
        var answer: [String: Any] = [
            "name": stored.name, "runtime": recipe["runtime"] ?? "", "guest": recipe["guest"] ?? "",
            "base": recipe["base"] ?? [:], "latestVersion": latest.number, "sha256": latest.sha256,
            "updatedAt": time, "updatedBy": "Sam",
        ]
        answer["image"] = latest.content.map { image($0, state) }
        return answer
    }

    static func failure(
        _ status: Int, _ code: String, message: String = "The service said no.", details: [String: Any]? = nil
    ) -> (Int, Data, [String: String]) {
        var error: [String: Any] = ["code": code, "message": message]
        if let details { error["details"] = details }
        return json(status, ["error": error])
    }

    private static func json(_ status: Int, _ value: [String: Any]) -> (Int, Data, [String: String]) {
        // Only strings, numbers and collections of them go in, which always encode.
        let data = (try? JSONSerialization.data(withJSONObject: value)) ?? Data()
        return (status, data, ["Content-Type": "application/json", "Cache-Control": "no-store"])
    }

    private static func object(_ data: Data) -> [String: Any]? {
        // Not JSON: the caller answers that.
        try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// On a Mac URLSession hands a stub the body as a stream.
    static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { return data }
            data.append(buffer, count: count)
        }
    }
}
