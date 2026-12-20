import Foundation

/// Runner records made through the API alone, and what their own credential may do: what a job could do with it.
extension BitbucketFixture {
    public struct ProbeRunner: Sendable {
        public let uuid: String
        public let name: String
        /// Yielded by the runner's own OAuth client, as the runner signs in (a form, not JSON).
        public let accessToken: String
        public let tokenLifetime: Int?
    }

    public enum ProbeCaller: Sendable {
        /// The account's token: the control that shows a call is well-formed.
        case administrator
        case runner(ProbeRunner)
    }

    public func makeProbeRunner(name: String) async throws -> ProbeRunner {
        adopt(entry("runner", name))
        let created = try await call("POST", "/pipelines-config/runners", body: try Self.runnerBody(name))
        guard created.ok, let runner = created.json as? [String: Any], let uuid = runner["uuid"] as? String,
            let client = runner["oauth_client"] as? [String: Any], let id = client["id"] as? String,
            let secret = client["secret"] as? String
        else { throw E2EError.failed("creating the probe runner failed: \(created.status)") }
        let endpoint = client["token_endpoint"] as? String ?? "https://auth.atlassian.com/oauth/token"
        // The runner's secret goes only to Atlassian.
        guard let host = URL(string: endpoint)?.host, endpoint.hasPrefix("https://"),
            host == "atlassian.com" || host.hasSuffix(".atlassian.com") || host == "bitbucket.org"
        else { throw E2EError.failed("unexpected token endpoint \(endpoint)") }
        let form = Self.formBody([
            "grant_type": "client_credentials", "client_id": id, "client_secret": secret,
            "audience": client["audience"] as? String ?? "api.atlassian.com",
        ])
        // Right after the runner is made, the sign-in service may not know its client yet ("invalid_client").
        let start = ContinuousClock.now
        var refusals = 0
        while true {
            let answer = try await Http.request(
                "POST", endpoint, headers: ["Content-Type": "application/x-www-form-urlencoded"], body: form)
            let object = answer.json as? [String: Any]
            if answer.ok, let token = object?["access_token"] as? String {
                print("[bitbucket] signed in after \(refusals) refusals, \(ContinuousClock.now - start)")
                return ProbeRunner(
                    uuid: uuid, name: name, accessToken: token, tokenLifetime: object?["expires_in"] as? Int)
            }
            let reason = [object?["error"], object?["error_description"]].compactMap { $0 as? String }
            guard reason.first == "invalid_client", ContinuousClock.now - start < .seconds(90) else {
                throw E2EError.failed(
                    "signing in as the probe runner failed: \(answer.status) \(reason.joined(separator: ": "))"
                        + " (endpoint \(endpoint), after \(refusals) earlier refusals)")
            }
            refusals += 1
            try await Task.sleep(for: .seconds(3))
        }
    }

    /// A runner record and the credential Atlassian's runner program starts with.
    public struct HostRunner: Sendable {
        public let name: String
        public let uuid: String
        public let workspaceUUID: String
        public let repositoryUUID: String
        public let clientID: String
        public let clientSecret: String
    }

    public func makeHostRunner(name: String, labels: [String]) async throws -> HostRunner {
        let repository = try await call("GET", "").json as? [String: Any]
        guard let repositoryUUID = repository?["uuid"] as? String,
            let workspaceUUID = (repository?["workspace"] as? [String: Any])?["uuid"] as? String
        else { throw E2EError.failed("cannot read the ids of \(scope) and its workspace") }
        adopt(entry("runner", name))
        let created = try await call(
            "POST", "/pipelines-config/runners", body: try Http.encode(["name": name, "labels": labels]))
        // The answer holds the secret, so an error names only the status.
        guard created.ok, let runner = created.json as? [String: Any], let uuid = runner["uuid"] as? String,
            let client = runner["oauth_client"] as? [String: Any], let id = client["id"] as? String,
            let secret = client["secret"] as? String
        else { throw E2EError.failed("creating the runner failed: \(created.status)") }
        return HostRunner(
            name: name, uuid: uuid, workspaceUUID: workspaceUUID, repositoryUUID: repositoryUUID, clientID: id,
            clientSecret: secret)
    }

    public func addRunner(as caller: ProbeCaller, name: String) async throws -> Int {
        adopt(entry("runner", name))
        return try await probe("POST", "/pipelines-config/runners", as: caller, body: try Self.runnerBody(name)).status
    }

    public func deleteRunner(_ uuid: String, as caller: ProbeCaller) async throws -> Int {
        try await probe("DELETE", "/pipelines-config/runners/\(Self.encode(uuid))", as: caller).status
    }

    /// Asks for `state` through each call seen in use, and returns every answer. The documented API has no such call.
    public func setState(_ state: String, of uuid: String, as caller: ProbeCaller) async throws -> [String] {
        let path = "/pipelines-config/runners/\(Self.encode(uuid))"
        let current = try await call("GET", path).json as? [String: Any] ?? [:]
        let full: [String: Any] = [
            "name": current["name"] ?? "", "labels": current["labels"] ?? [], "state": ["status": state],
        ]
        let attempts: [(String, String, [String: Any])] = [
            ("PUT \(path)", path, full), ("PUT …/state", "\(path)/state", ["status": state]),
        ]
        var answers: [String] = []
        for (_, target, body) in attempts {
            let response = try await probe("PUT", target, as: caller, body: try Http.encode(body))
            answers.append("\(target.hasSuffix("/state") ? "PUT runner/state" : "PUT runner"): \(response.status)")
            if try await runnerState(uuid) == state { break }
        }
        return answers
    }

    public func runnerState(_ uuid: String) async throws -> String? {
        let response = try await call("GET", "/pipelines-config/runners/\(Self.encode(uuid))")
        return ((response.json as? [String: Any])?["state"] as? [String: Any])?["status"] as? String
    }

    public func runnerID(named name: String) async throws -> String? {
        let response = try await call("GET", "/pipelines-config/runners?pagelen=100")
        let values = (response.json as? [String: Any])?["values"] as? [[String: Any]] ?? []
        return values.first { $0["name"] as? String == name }?["uuid"] as? String
    }

    private static func runnerBody(_ name: String) throws -> Data {
        try Http.encode(["name": name, "labels": ["self.hosted", "linux.shell", "ke2e.probe"]])
    }

    private func probe(_ method: String, _ path: String, as caller: ProbeCaller, body: Data? = nil) async throws
        -> Http.Response
    {
        guard case .runner(let runner) = caller else { return try await call(method, path, body: body) }
        return try await Http.request(
            method, "\(Self.apiBase)/repositories/\(scope)\(path)",
            headers: ["Authorization": "Bearer \(runner.accessToken)"], body: body, timeout: 60)
    }
}
