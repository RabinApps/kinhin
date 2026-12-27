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

    private struct Stored {
        var name: String
        var versions: [(number: Int, document: String, sha256: String)]
        var last: Int
    }

    private struct State {
        var recipes: [String: Stored] = [:]
        var requests: [Request] = []
        var workspaces: [[String: String]]
    }

    static let workspace = "0b6f1f0e-8a55-4c6e-9d0a-0d8f5b1f2a11"
    private static let time = "2026-12-27T21:00:00.000Z"
    private let state: Mutex<State>

    init(workspaces: [[String: String]] = [["id": FakeRecipeService.workspace, "role": "owner", "name": "Acme"]]) {
        state = Mutex(State(workspaces: workspaces))
    }

    var requests: [Request] { state.withLock { $0.requests } }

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
            guard route.count >= 3, route[0] == "workspaces", route[2] == "recipes",
                state.workspaces.contains(where: { $0["id"] == route[1] })
            else { return Self.failure(404, "NOT_FOUND") }
            return Self.recipes(method, Array(route.dropFirst(3)), body, &state)
        }
    }

    private static func recipes(
        _ method: String, _ rest: [String], _ body: Data, _ state: inout State
    ) -> (Int, Data, [String: String]) {
        guard let name = rest.first else {
            let list = state.recipes.values.filter { !$0.versions.isEmpty }.sorted { $0.name < $1.name }
            return json(200, ["recipes": list.map(summary)])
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
                200, ["versions": stored.versions.reversed().map { version(stored.name, $0.number, $0.sha256) }])
        }
        let wanted = rest[2] == "latest" ? latest.number : Int(rest[2])
        guard let found = stored.versions.first(where: { $0.number == wanted }) else {
            return failure(404, "NOT_FOUND")
        }
        return json(
            200, ["version": version(stored.name, found.number, found.sha256), "document": found.document])
    }

    private static func save(_ name: String, _ body: Data, _ state: inout State) -> (Int, Data, [String: String]) {
        guard let request = object(body), let document = request["document"] as? String,
            let hash = request["sha256"] as? String, let parent = request["parent"] as? Int
        else { return failure(400, "INVALID_REQUEST") }
        guard RecipeDocument.sha256(of: document) == hash else { return failure(400, "HASH_MISMATCH") }
        let latest = state.recipes[name.lowercased()]?.versions.last
        if let latest, latest.sha256 == hash {
            return json(200, ["version": version(name, latest.number, hash)])
        }
        guard (latest?.number ?? 0) == parent else {
            return failure(409, "VERSION_CONFLICT", details: ["latestVersion": latest?.number ?? 0])
        }
        let number = append(name, document, hash, to: &state)
        return json(201, ["version": version(name, number, hash)])
    }

    private static func append(_ name: String, _ document: String, _ hash: String, to state: inout State) -> Int {
        var stored = state.recipes[name.lowercased()] ?? Stored(name: name, versions: [], last: 0)
        stored.last += 1
        stored.versions.append((stored.last, document, hash))
        state.recipes[name.lowercased()] = stored
        return stored.last
    }

    // MARK: - Answers

    private static func version(_ name: String, _ number: Int, _ hash: String) -> [String: Any] {
        ["name": name, "version": number, "sha256": hash, "createdAt": time, "createdBy": "Sam"]
    }

    private static func summary(_ stored: Stored) -> [String: Any] {
        let latest = stored.versions[stored.versions.count - 1]
        let recipe = object(Data(latest.document.utf8)) ?? [:]
        return [
            "name": stored.name, "runtime": recipe["runtime"] ?? "", "guest": recipe["guest"] ?? "",
            "base": recipe["base"] ?? [:], "latestVersion": latest.number, "sha256": latest.sha256,
            "updatedAt": time, "updatedBy": "Sam",
        ]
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
