import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The Stacks API of Buildkite's agent API: what reserving a job and issuing its acquisition token takes. It
/// authenticates with the cluster agent token, which stays on this Mac.
/// https://buildkite.com/docs/apis/agent-api/stacks
struct BuildkiteStacksClient: Sendable {
    static let apiBase = "https://agent.buildkite.com/v3"

    let transport: ForgeTransport

    init(agentToken: String, session: URLSession) {
        self.transport = ForgeTransport(session: session, forge: .buildkite, authorization: .agentToken(agentToken))
    }

    struct ScheduledJob: Decodable, Sendable, Equatable {
        let id: String
        let priority: Int?
        let agentQueryRules: [String]?

        enum CodingKeys: String, CodingKey {
            case id, priority
            case agentQueryRules = "agent_query_rules"
        }
    }

    struct ScheduledJobsPage: Decodable, Sendable {
        let jobs: [ScheduledJob]
        let pageInfo: PageInfo?
        let clusterQueue: ClusterQueue?

        struct PageInfo: Decodable, Sendable {
            let hasNextPage: Bool
            let endCursor: String?

            enum CodingKeys: String, CodingKey {
                case hasNextPage = "has_next_page"
                case endCursor = "end_cursor"
            }
        }

        struct ClusterQueue: Decodable, Sendable {
            let dispatchPaused: Bool?

            enum CodingKeys: String, CodingKey { case dispatchPaused = "dispatch_paused" }
        }

        enum CodingKeys: String, CodingKey {
            case jobs
            case pageInfo = "page_info"
            case clusterQueue = "cluster_queue"
        }
    }

    /// Registers (or re-registers, which is safe) the stack `key` on `queue`.
    func register(key: String, queue: String) async throws {
        let body: [String: Any] = ["key": key, "type": "custom", "queue_key": queue, "metadata": [String: String]()]
        _ = try await send("POST", ["stacks", "register"], body: body)
    }

    /// One page of the queue's scheduled jobs that no stack holds.
    func scheduledJobs(key: String, queue: String, after: String?) async throws -> ScheduledJobsPage {
        var query = [URLQueryItem(name: "queue_key", value: queue), URLQueryItem(name: "limit", value: "100")]
        if let after { query.append(URLQueryItem(name: "after", value: after)) }
        let data = try await send("GET", ["stacks", key, "scheduled-jobs"], query: query)
        return try decode(data, "scheduled jobs")
    }

    /// Holds `jobID` for this stack for `seconds`; false when it could not be reserved.
    func reserve(key: String, jobID: String, seconds: Int) async throws -> Bool {
        struct Reply: Decodable { let reserved: [String] }
        let body: [String: Any] = ["job_uuids": [jobID], "reservation_expiry_seconds": seconds]
        let data = try await send("PUT", ["stacks", key, "scheduled-jobs", "batch-reserve"], body: body)
        let reply: Reply = try decode(data, "reservation")
        return reply.reserved.contains(jobID)
    }

    /// A token that registers one agent which can acquire `jobID` only; nil when none was issued.
    func acquisitionToken(key: String, jobID: String, seconds: Int) async throws -> String? {
        struct Reply: Decodable {
            struct Issued: Decodable {
                let jobID: String
                let token: String

                enum CodingKeys: String, CodingKey {
                    case jobID = "job_uuid"
                    case token = "job_acquisition_token"
                }
            }
            let tokens: [Issued]

            enum CodingKeys: String, CodingKey { case tokens = "job_acquisition_tokens" }
        }
        let body: [String: Any] = ["job_uuids": [jobID], "token_lifetime_seconds": seconds]
        let data = try await send("POST", ["stacks", key, "job-acquisition-tokens"], body: body)
        let reply: Reply = try decode(data, "job acquisition token")
        return reply.tokens.first { $0.jobID == jobID && !$0.token.isEmpty }?.token
    }

    /// The state of each of `jobIDs`.
    func jobStates(key: String, jobIDs: [String]) async throws -> [String: String] {
        struct Reply: Decodable { let states: [String: String] }
        let data = try await send("POST", ["stacks", key, "jobs", "get-states"], body: ["job_uuids": jobIDs])
        let reply: Reply = try decode(data, "job states")
        return reply.states
    }

    private func send(
        _ method: String, _ path: [String], query: [URLQueryItem] = [], body: [String: Any]? = nil
    ) async throws -> Data {
        let encoded = path.map(BuildkiteClient.encodePathSegment).joined(separator: "/")
        var components = URLComponents(string: Self.apiBase)
        components?.percentEncodedPath += "/" + encoded
        components?.queryItems = query.isEmpty ? nil : query
        guard let url = components?.url else {
            throw ForgeAPIError.decoding(forge: .buildkite, what: "a Stacks API address for \(encoded)")
        }
        let json = try body.map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) }
        return try await transport.send(method, url, body: json).0
    }

    private func decode<T: Decodable>(_ data: Data, _ what: String) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ForgeAPIError.decoding(forge: .buildkite, what: "\(what): \(error.localizedDescription)")
        }
    }
}
