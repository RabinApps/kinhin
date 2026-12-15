import Foundation

// MARK: - Machine API (`/api/machines/me/…`)

/// Who may send jobs to a machine: only its owner's own jobs, or anyone's in
/// the workspaces it takes jobs from.
public enum RelaySharing: String, Sendable, Codable, CaseIterable {
    case onlyMe = "only_me"
    case anyone

    /// The CLI spelling (`only-me`, `anyone`).
    public var choice: String { self == .onlyMe ? "only-me" : "anyone" }

    public init?(choice: String) {
        switch choice.lowercased() {
        case "only-me", "only_me", "me": self = .onlyMe
        case "anyone": self = .anyone
        default: return nil
        }
    }
}

/// One of the owner's workspaces.
public struct RelayWorkspace: Sendable, Codable, Equatable {
    public let id: String
    public let name: String
    public let slug: String?
}

/// Which workspaces the machine takes jobs from (`workspaces`) and which of
/// its owner's it could (`others`), with its sharing.
public struct RelayMachineWorkspaces: Sendable, Codable, Equatable {
    public struct Machine: Sendable, Codable, Equatable {
        public let id: String
        public let name: String
        public let sharing: String
    }

    public let machine: Machine
    public let workspaces: [RelayWorkspace]
    public let others: [RelayWorkspace]
}

/// A filter for the jobs list: every field optional, as the server reads them.
public struct RelayJobsQuery: Sendable, Equatable {
    public var limit: Int?
    /// Jobs that finished before this time (ms since the epoch): the next page.
    public var before: Int?
    /// Jobs that finished after this time (ms since the epoch).
    public var since: Int?
    public var repo: String?
    public var workflow: String?
    /// `success`, `failure`, `cancelled`, …
    public var result: String?

    public init(
        limit: Int? = nil, before: Int? = nil, since: Int? = nil, repo: String? = nil, workflow: String? = nil,
        result: String? = nil
    ) {
        self.limit = limit
        self.before = before
        self.since = since
        self.repo = repo
        self.workflow = workflow
        self.result = result
    }

    var queryItems: [URLQueryItem] {
        [
            ("limit", limit.map(String.init)), ("before", before.map(String.init)), ("since", since.map(String.init)),
            ("repo", repo), ("workflow", workflow), ("result", result),
        ].compactMap { key, value in value.map { URLQueryItem(name: key, value: $0) } }
    }
}

/// The machine's Relay settings (`/api/machines/me/settings`).
public struct RelayMachineSettings: Codable, Sendable, Equatable {
    public var sharing: RelaySharing
    /// Workspace ids the machine takes jobs from.
    public var workspaces: [String]
    /// Per-repo tool cache, total cache, and days unused before a cache expires.
    public var cacheGb: Int
    public var cacheTotalGb: Int
    public var cacheDays: Int
    public var dockerCacheGb: Int
    /// Whether jobs in the machine's VMs may reach the local network.
    public var localNetwork: Bool
}

/// A change to some of the machine's settings; nil fields are left as they are.
public struct RelayMachineSettingsUpdate: Encodable, Sendable, Equatable {
    public var sharing: RelaySharing?
    public var workspaces: [String]?
    public var cacheGb: Int?
    public var cacheTotalGb: Int?
    public var cacheDays: Int?
    public var dockerCacheGb: Int?
    public var localNetwork: Bool?

    public init(
        sharing: RelaySharing? = nil, workspaces: [String]? = nil, cacheGb: Int? = nil, cacheTotalGb: Int? = nil,
        cacheDays: Int? = nil, dockerCacheGb: Int? = nil, localNetwork: Bool? = nil
    ) {
        self.sharing = sharing
        self.workspaces = workspaces
        self.cacheGb = cacheGb
        self.cacheTotalGb = cacheTotalGb
        self.cacheDays = cacheDays
        self.dockerCacheGb = dockerCacheGb
        self.localNetwork = localNetwork
    }

    /// Sets one setting from `kinhin relay settings KEY VALUE`; false when the key or value isn't one.
    public mutating func set(_ key: String, _ value: String) -> Bool {
        func int(_ range: ClosedRange<Int>) -> Int? { Int(value).flatMap { range.contains($0) ? $0 : nil } }
        func bool() -> Bool? {
            ["true", "on", "yes"].contains(value) ? true : ["false", "off", "no"].contains(value) ? false : nil
        }
        switch key {
        case "sharing":
            sharing = RelaySharing(choice: value) ?? RelaySharing(rawValue: value)
            return sharing != nil
        case "workspaces":
            workspaces = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            return true
        case "cache-gb":
            cacheGb = int(0...10_000)
            return cacheGb != nil
        case "cache-total-gb":
            cacheTotalGb = int(0...10_000)
            return cacheTotalGb != nil
        case "cache-days":
            cacheDays = int(1...365)
            return cacheDays != nil
        case "docker-cache-gb":
            dockerCacheGb = int(0...10_000)
            return dockerCacheGb != nil
        case "local-network":
            localNetwork = bool()
            return localNetwork != nil
        default:
            return false
        }
    }

    /// The keys `set` takes.
    public static let keys = [
        "sharing", "workspaces", "cache-gb", "cache-total-gb", "cache-days", "docker-cache-gb", "local-network",
    ]
}

extension RelayClient {
    /// Machine-token calls for one machine.
    struct Machine: Sendable {
        let client: RelayClient
        let token: String

        /// GET /api/machines/me: the machine as the server sees it.
        func me() async throws -> [String: Any] {
            try await client.machineCall("GET", "/api/machines/me", token: token, feature: "reading the machine").object
        }

        /// GET /api/machines/me/workspaces, or PUT/DELETE one workspace (add or remove it).
        func workspaces(change: (add: Bool, id: String)? = nil) async throws -> RelayMachineWorkspaces {
            var path = "/api/machines/me/workspaces"
            var method = "GET"
            if let change {
                let id = change.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(["/"]))
                path += "/" + (id ?? change.id)
                method = change.add ? "PUT" : "DELETE"
            }
            let reply = try await client.machineCall(method, path, token: token, feature: "choosing workspaces")
            return try decode(reply, as: RelayMachineWorkspaces.self, what: "workspaces")
        }

        /// PUT /api/machines/me/sharing; returns the sharing the server now has.
        func setSharing(_ sharing: RelaySharing) async throws -> RelaySharing {
            let reply = try await client.machineCall(
                "PUT", "/api/machines/me/sharing", token: token, body: ["sharing": sharing.rawValue],
                feature: "sharing")
            guard let machine = reply.object["machine"] as? [String: Any],
                let now = (machine["sharing"] as? String).flatMap(RelaySharing.init(rawValue:))
            else { throw RelayError.unexpectedResponse("sharing") }
            return now
        }

        /// POST /api/machines/me/pause|resume. Returns whether the machine is running a job (it finishes it first).
        @discardableResult
        func setPaused(_ paused: Bool) async throws -> Bool {
            let reply = try await client.machineCall(
                "POST", "/api/machines/me/\(paused ? "pause" : "resume")", token: token,
                feature: paused ? "pausing" : "resuming")
            guard let machine = reply.object["machine"] as? [String: Any] else {
                throw RelayError.unexpectedResponse(paused ? "pause" : "resume")
            }
            return ((machine["status"] as? [String: Any])?["state"] as? String) == "busy"
        }

        /// GET /api/machines/me/jobs: a week of this machine's jobs, as JSON
        /// (`{active, jobs, next}`), passed through unchanged for `--json`.
        func jobs(_ query: RelayJobsQuery = RelayJobsQuery()) async throws -> Data {
            var components = URLComponents()
            components.path = "/api/machines/me/jobs"
            let items = query.queryItems
            components.queryItems = items.isEmpty ? nil : items
            let path = components.string ?? "/api/machines/me/jobs"
            let reply = try await client.machineCall("GET", path, token: token, feature: "listing jobs")
            return try JSONSerialization.data(
                withJSONObject: reply.json ?? ["jobs": [], "next": NSNull()], options: [.sortedKeys])
        }

        /// GET /api/machines/me/jobs/<id> plus, for a failed job the server sent
        /// without its failure, /failure: `{job, steps, failure}`, or nil when the
        /// job did not run here or is older than a week.
        func job(id: Int) async throws -> Data? {
            let detail = try await client.machineCall(
                "GET", "/api/machines/me/jobs/\(id)", token: token, feature: "reading a job")
            guard detail.status != 404 else { return nil }
            let body = detail.object
            var failure: Any = body["failure"] ?? NSNull()
            if body["failure"] == nil, (body["job"] as? [String: Any])?["conclusion"] as? String == "failure" {
                let reply = try await client.machineCall(
                    "GET", "/api/machines/me/jobs/\(id)/failure", token: token, feature: "reading a job's failure")
                if reply.status != 404, let json = reply.json { failure = json }
            }
            let out: [String: Any] = [
                "job": body["job"] ?? NSNull(), "steps": body["steps"] ?? NSNull(), "failure": failure,
            ]
            return try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])
        }

        /// GET /api/machines/me/settings, or PUT a change to it; the settings the server now has.
        func settings(_ update: RelayMachineSettingsUpdate? = nil) async throws -> RelayMachineSettings {
            var body: [String: Any]?
            if let update {
                let data = try RelayJSON.encoder.encode(update)
                body = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            }
            let reply = try await client.machineCall(
                update == nil ? "GET" : "PUT", "/api/machines/me/settings", token: token, body: body,
                feature: "machine settings")
            guard let values = reply.object["values"] else { throw RelayError.unexpectedResponse("settings") }
            guard let settings = RelayJSON.decode(RelayMachineSettings.self, from: values) else {
                throw RelayError.unexpectedResponse("settings")
            }
            return settings
        }

        /// POST /api/machines/me/feedback (a message, a crash report).
        func sendFeedback(message: String, category: String = "other", contact: Bool = true) async throws {
            _ = try await client.machineCall(
                "POST", "/api/machines/me/feedback", token: token,
                body: ["message": message, "category": category, "contact": contact], feature: "sending feedback")
        }

        private func decode<T: Decodable>(_ reply: RelayClient.Reply, as: T.Type, what: String) throws -> T {
            // Either failure is the same unexpected response, thrown below.
            guard let json = reply.json, let data = try? JSONSerialization.data(withJSONObject: json),
                // Same: a body that doesn't decode is an unexpected response.
                let value = try? JSONDecoder().decode(T.self, from: data)
            else { throw RelayError.unexpectedResponse(what) }
            return value
        }
    }

    func machine(token: String) -> Machine { Machine(client: self, token: token) }
}
