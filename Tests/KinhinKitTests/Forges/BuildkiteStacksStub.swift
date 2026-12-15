import Foundation
import Synchronization

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The REST and Stacks API answers a Buildkite forge reads, over `StubProtocol`, as the docs give them
/// (https://buildkite.com/docs/apis/agent-api/stacks). Records every request.
final class BuildkiteStacksStub: Sendable {
    struct Job: Sendable {
        var id: String
        var rules: [String] = ["queue=kinhin"]
        var priority = 0
        var state = "scheduled"
    }

    struct Request: Sendable {
        let method: String
        let path: String
        let authorization: String
        let body: String
    }

    private struct State {
        var jobs: [Job] = []
        var states: [String: String] = [:]
        var notReserved: Set<String> = []
        var notIssued: Set<String> = []
        var paused = false
        var failing = false
        var reserved: Set<String> = []
        var requests: [Request] = []
    }

    private let state = Mutex(State())

    var jobs: [Job] {
        get { state.withLock { $0.jobs } }
        set { state.withLock { $0.jobs = newValue } }
    }
    var states: [String: String] {
        get { state.withLock { $0.states } }
        set { state.withLock { $0.states = newValue } }
    }
    var notReserved: Set<String> {
        get { state.withLock { $0.notReserved } }
        set { state.withLock { $0.notReserved = newValue } }
    }
    var notIssued: Set<String> {
        get { state.withLock { $0.notIssued } }
        set { state.withLock { $0.notIssued = newValue } }
    }
    var paused: Bool {
        get { state.withLock { $0.paused } }
        set { state.withLock { $0.paused = newValue } }
    }
    /// Every request is answered with an error.
    var failing: Bool {
        get { state.withLock { $0.failing } }
        set { state.withLock { $0.failing = newValue } }
    }
    var requests: [Request] { state.withLock { $0.requests } }

    func requests(_ suffix: String) -> [Request] { requests.filter { $0.path.hasSuffix(suffix) } }

    static func id(_ n: Int) -> String { String(format: "00000000-0000-4000-8000-%012d", n) }

    func session() -> URLSession {
        StubProtocol.handler = { [self] request in
            let (status, object) = failing ? (500, ["message": "stack is gone"]) : answer(request)
            return (status, (try? JSONSerialization.data(withJSONObject: object)) ?? Data(), [:])
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }

    func forge(session: URLSession, account: String = "buildkite", labels: [String] = ["queue=kinhin"])
        -> BuildkiteForge
    {
        BuildkiteForge(
            credentials: ForgeCredentials(forge: .buildkite, token: "bkua", scope: "acme/default"), labels: labels,
            client: BuildkiteClient(
                credentials: BuildkiteCredentials(token: "bkua", scope: "acme/default"), session: session),
            cluster: BuildkiteCluster(id: "c-1", name: "default"), agentToken: "bkct-cluster", account: account,
            listTTL: 0, host: "mini.local")
    }

    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }

    private func answer(_ request: URLRequest) -> (Int, Any) {
        let path = request.url?.path ?? ""
        let body = Self.body(of: request)
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let asked = json["job_uuids"] as? [String] ?? []
        return state.withLock { state -> (Int, Any) in
            state.requests.append(
                Request(
                    method: request.httpMethod ?? "", path: path,
                    authorization: request.value(forHTTPHeaderField: "Authorization") ?? "",
                    body: String(decoding: body, as: UTF8.self)))
            if path.hasSuffix("/stacks/register") { return (201, ["state": "connected"]) }
            if path.hasSuffix("/scheduled-jobs/batch-reserve") {
                let reserved = asked.filter { !state.notReserved.contains($0) }
                state.reserved.formUnion(reserved)
                return (200, ["reserved": reserved, "not_reserved": asked.filter { state.notReserved.contains($0) }])
            }
            if path.hasSuffix("/scheduled-jobs") {
                let listed = state.jobs.filter { $0.state == "scheduled" && !state.reserved.contains($0.id) }
                return (
                    200,
                    [
                        "jobs": listed.map {
                            ["id": $0.id, "priority": $0.priority, "agent_query_rules": $0.rules] as [String: Any]
                        },
                        "page_info": ["has_next_page": false],
                        "cluster_queue": ["id": "q-1", "dispatch_paused": state.paused],
                    ]
                )
            }
            if path.hasSuffix("/job-acquisition-tokens") {
                let issued = asked.filter { !state.notIssued.contains($0) }
                return (
                    201,
                    [
                        "job_acquisition_tokens": issued.map {
                            ["job_uuid": $0, "job_acquisition_token": "bkjat_\($0)"]
                        },
                        "not_issued": asked.filter { state.notIssued.contains($0) },
                    ]
                )
            }
            if path.hasSuffix("/jobs/get-states") {
                return (200, ["states": state.states.filter { asked.contains($0.key) }])
            }
            if path.hasSuffix("/builds") {
                let jobs: [[String: Any]] = state.jobs.map {
                    [
                        "id": $0.id, "type": "script", "name": "build",
                        "state": state.reserved.contains($0.id) && $0.state == "scheduled" ? "reserved" : $0.state,
                        "agent_query_rules": $0.rules, "cluster_id": "c-1",
                    ]
                }
                return (200, [["pipeline": ["slug": "app"], "number": 1, "jobs": jobs]])
            }
            if path.hasSuffix("/agents") { return (200, [Any]()) }
            return (404, ["message": "not found"])
        }
    }
}
