import Foundation

// Every Kinhin Relay machine-socket shape, and nothing else: the one file to
// change when the gateway's protocol moves. It follows kinhin-relay's machine
// contract (packages/machine-protocol, Effect Schema served as an Effect RPC
// group with JSON serialization), vendored as Tests/RelayContract/machine-contract.json;
// `RelayContractTests` checks these shapes against that file.

enum RelayProtocol {
    /// The machine protocol this kinhin speaks. There is no v1 path.
    static let version = 2
    /// The socket's requests.
    enum Tag {
        /// The first request: a stream that carries everything the gateway has to say.
        static let connect = "Connect"
        static let status = "Status"
        static let jobUpdate = "JobUpdate"
        static let tokenSaved = "TokenSaved"
    }
    /// What this kinhin can do beyond the protocol's minimum.
    static let capabilities = ["rotatesToken", "hearsWaiting", "jobFinished"]
    /// The client name in Connect and the key of `x-clients` in the gateway's OpenAPI file.
    static let clientName = "kinhin"
    /// The discriminator of Connect stream items.
    static let itemType = "type"
    /// The longest the gateway waits between Status requests.
    static let maxStatusInterval: Duration = .seconds(30)
}

enum RelayOS: String, Codable, Sendable, Equatable {
    case linux, macos, windows
}

enum RelayArch: String, Codable, Sendable, Equatable {
    case x64, arm64, arm
}

// MARK: - Request payloads, machine → gateway

/// The Connect request: who is calling and every pool it offers. The first
/// pool is the machine's own place.
struct RelayConnect: Encodable, Equatable, Sendable {
    struct Client: Encodable, Equatable, Sendable {
        var name = RelayProtocol.clientName
        var version: String
    }

    var protocolVersion = RelayProtocol.version
    var machineId: String
    var client: Client
    var runnerVersion: String
    var device: RelayDevice?
    var pools: [RelayPool]
    var capabilities = RelayProtocol.capabilities

    enum CodingKeys: String, CodingKey {
        case machineId, client, runnerVersion, device, pools, capabilities
        case protocolVersion = "protocol"
    }
}

/// The device, as kinhin reads it. Every part but `kind` is optional.
struct RelayDevice: Encodable, Equatable, Sendable {
    enum Kind: String, Encodable, Sendable { case laptop, desktop, server, vm, unknown }

    var kind: Kind
    var modelId: String?
    var cpuCores: Int?
    var memoryMb: Int?
    var osVersion: String?
}

/// One pool the machine offers: where its jobs run and how many at once.
/// `vm` is each job's VM or container size.
struct RelayPool: Encodable, Equatable, Sendable {
    struct VM: Encodable, Equatable, Sendable {
        var cpus: Int
        var memoryGb: Int
        var cacheGb: Int?
        var dockerCacheGb: Int?
    }

    var id: String
    var os: RelayOS
    var arch: RelayArch
    var labels: [String]
    var slots: Int
    var vm: VM?
}

/// The Status request (the heartbeat): jobs running per pool, the disk, and
/// the runner version when it changed while connected.
struct RelayStatus: Encodable, Equatable, Sendable {
    struct PoolRunning: Encodable, Equatable, Sendable {
        var id: String
        var running: Int
    }

    struct Disk: Encodable, Equatable, Sendable {
        var freeMb: Int
        var totalMb: Int
    }

    var pools: [PoolRunning]
    var runnerVersion: String?
    var disk: Disk?
}

/// CPU and memory of a job's instance over its run. CPU is a share of the instance's cores (0–1).
struct RelayJobUsage: Encodable, Equatable, Sendable {
    var cpuP95: Double
    var cpuPeak: Double
    var memoryP95Mb: Int
    var memoryPeakMb: Int
    var cpus: Int
    var memoryMb: Int
    var samples: Int
}

/// The JobUpdate request. `finished` means the runner exited cleanly (the
/// job's result comes in `job_finished`); `failed` that it could not start or
/// exited with an error; `declined` hands the run back before starting it,
/// and the gateway sends it elsewhere at once.
struct RelayJobUpdate: Encodable, Equatable, Sendable {
    enum State: String, Encodable, Sendable { case started, finished, failed, declined }

    var routeId: String
    var state: State
    var message: String?
    var usage: RelayJobUsage?
}

// MARK: - Connect stream items, gateway → machine

/// The job a run hands the machine, for it to show.
struct RelayRunJob: Decodable, Equatable, Sendable {
    var name: String
    var workflow: String?
    var repo: String?
    var url: String?
    var runAttempt: Int?
    var typicalMs: Int?
    /// Whether the job may save to its repo's caches (only trusted runs).
    var savesCache: Bool?
}

/// A run: one GitHub JIT config for one job, for one of the machine's pools.
struct RelayRun: Equatable, Sendable {
    var routeId: String
    var poolId: String
    var jitConfig: String
    var job: RelayRunJob?

    var savesCache: Bool { job?.savesCache ?? false }
}

struct RelayQueueEntry: Decodable, Equatable, Sendable {
    var repo: String
    var since: Int
    var name: String?
    var workflow: String?
}

/// Jobs that wait for a slot here, the longest-waiting few, and when jobs in
/// the last hour went elsewhere because every slot was busy (epoch ms).
struct RelayWaiting: Equatable, Sendable {
    var jobs: Int
    var queue: [RelayQueueEntry]
    var spilled: [Int]
    var message: String
}

/// GitHub's word that a job this machine ran finished.
struct RelayFinishedJob: Equatable, Sendable {
    var routeId: String
    var jobId: Int
    /// GitHub's conclusion: success, failure, cancelled…
    var conclusion: String
    var message: String
}

/// One item of the Connect stream. Items of a type this kinhin doesn't know
/// decode as `unknown` and are skipped.
enum RelayAssignment: Equatable, Sendable {
    case run(RelayRun)
    case paused(Bool, by: String?, message: String)
    case waiting(RelayWaiting)
    case jobFinished(RelayFinishedJob)
    case token(String)
    case upgradeRequired(minimum: String, message: String)
    case unknown(type: String)

    /// Decodes one item, or nil when a known item is missing what it needs.
    static func decode(_ item: Any) -> RelayAssignment? {
        guard let object = item as? [String: Any], let type = object[RelayProtocol.itemType] as? String else {
            return nil
        }
        func text(_ key: String) -> String? { (object[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        switch type {
        case "run":
            guard let routeId = text("routeId"), let poolId = text("poolId"), let jitConfig = text("jitConfig") else {
                return nil
            }
            // A job that doesn't parse leaves the run without a name; the run still runs.
            let job = object["job"].flatMap { RelayJSON.decode(RelayRunJob.self, from: $0) }
            return .run(RelayRun(routeId: routeId, poolId: poolId, jitConfig: jitConfig, job: job))
        case "paused":
            guard let paused = object["paused"] as? Bool else { return nil }
            return .paused(paused, by: object["by"] as? String, message: object["message"] as? String ?? "")
        case "waiting":
            guard let jobs = object["jobs"] as? Int else { return nil }
            let queue = (object["queue"] as? [Any] ?? []).compactMap {
                RelayJSON.decode(RelayQueueEntry.self, from: $0)
            }
            return .waiting(
                RelayWaiting(
                    jobs: jobs, queue: queue, spilled: object["spilled"] as? [Int] ?? [],
                    message: object["message"] as? String ?? ""))
        case "job_finished":
            guard let routeId = text("routeId") else { return nil }
            return .jobFinished(
                RelayFinishedJob(
                    routeId: routeId, jobId: object["jobId"] as? Int ?? 0,
                    conclusion: object["conclusion"] as? String ?? "unknown",
                    message: object["message"] as? String ?? ""))
        case "token":
            guard let token = text("token") else { return nil }
            return .token(token)
        case "upgrade_required":
            guard let minimum = text("minimum") else { return nil }
            return .upgradeRequired(minimum: minimum, message: object["message"] as? String ?? "")
        default:
            return .unknown(type: type)
        }
    }
}

// MARK: - Effect RPC envelope

/// A frame the machine sends: a request, an ack of a stream chunk, an interrupt, or a ping.
enum RelayClientFrame: Sendable, Equatable {
    case request(id: String, tag: String, payload: Data)
    case ack(requestId: String)
    case interrupt(requestId: String)
    case ping

    /// A request whose payload is `payload` encoded as JSON.
    static func request(id: String, tag: String, _ payload: some Encodable) throws -> RelayClientFrame {
        .request(id: id, tag: tag, payload: try RelayJSON.encoder.encode(payload))
    }

    /// A request with an empty payload (TokenSaved).
    static func request(id: String, tag: String) -> RelayClientFrame {
        .request(id: id, tag: tag, payload: Data("{}".utf8))
    }

    func encoded() throws -> String {
        let object: [String: Any]
        switch self {
        case .request(let id, let tag, let payload):
            let body = try JSONSerialization.jsonObject(with: payload, options: [.fragmentsAllowed])
            object = ["_tag": "Request", "id": id, "tag": tag, "payload": body, "headers": [Any]()]
        case .ack(let requestId): object = ["_tag": "Ack", "requestId": requestId]
        case .interrupt(let requestId): object = ["_tag": "Interrupt", "requestId": requestId, "interruptors": [Any]()]
        case .ping: object = ["_tag": "Ping"]
        }
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
}

/// Why the gateway refused a request (`ProtocolError`).
struct RelayProtocolError: Error, Equatable, Sendable {
    /// version_mismatch, invalid_message or upgrade_required (others are read too).
    var code: String
    var message: String
}

/// A frame the gateway sends.
enum RelayServerFrame: Sendable, Equatable {
    /// Connect stream items for request `requestId`; items that don't decode are counted in `dropped`.
    case chunk(requestId: String, items: [RelayAssignment], dropped: Int)
    /// A request ended: nil on success, else why it was refused.
    case exit(requestId: String, failure: RelayProtocolError?)
    case pong
    case unknown(tag: String)

    enum DecodeFailure: Error, Equatable {
        case invalidJSON
        case invalidFrame(String)
    }

    static func decode(_ text: String) -> Result<RelayServerFrame, DecodeFailure> {
        // Text that isn't JSON is reported as invalidJSON, below.
        guard let object = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any],
            let tag = object["_tag"] as? String
        else { return .failure(.invalidJSON) }
        switch tag {
        case "Chunk":
            guard let id = RelayJSON.requestID(object["requestId"]), let values = object["values"] as? [Any] else {
                return .failure(.invalidFrame("Chunk without a request id or values"))
            }
            let items = values.compactMap(RelayAssignment.decode)
            return .success(.chunk(requestId: id, items: items, dropped: values.count - items.count))
        case "Exit":
            guard let id = RelayJSON.requestID(object["requestId"]), let exit = object["exit"] as? [String: Any] else {
                return .failure(.invalidFrame("Exit without a request id or exit"))
            }
            if exit["_tag"] as? String == "Success" { return .success(.exit(requestId: id, failure: nil)) }
            return .success(.exit(requestId: id, failure: RelayJSON.protocolError(in: exit["cause"])))
        case "Pong":
            return .success(.pong)
        default:
            return .success(.unknown(tag: tag))
        }
    }
}

// MARK: - JSON helpers

enum RelayJSON {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()

    /// Decodes `T` from a JSONSerialization value, or nil.
    static func decode<T: Decodable>(_ type: T.Type, from value: Any) -> T? {
        // A value that won't serialize or decode is treated as absent: the gateway may add shapes kinhin ignores.
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]) else {
            return nil
        }
        // Same: a shape that doesn't decode is treated as absent.
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Request ids are strings (Effect serializes its bigint ids so); numbers are read too.
    static func requestID(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let number = value as? Int { return String(number) }
        return nil
    }

    /// The ProtocolError in an Exit's cause (`[{_tag: "Fail", error: {code, message}}]`), read loosely.
    static func protocolError(in cause: Any?) -> RelayProtocolError {
        let failures = cause as? [Any] ?? [cause as Any]
        for failure in failures {
            guard let error = (failure as? [String: Any])?["error"] as? [String: Any] else { continue }
            return RelayProtocolError(
                code: error["code"] as? String ?? "unknown",
                message: error["message"] as? String ?? "the request failed")
        }
        return RelayProtocolError(code: "unknown", message: "the request failed")
    }
}
