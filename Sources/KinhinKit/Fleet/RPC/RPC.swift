import Foundation

// MARK: - Wire types

/// All RPC methods the daemon serves.
public enum RPCMethod: String, Codable, Sendable, CaseIterable {
    case status
    case start
    case stop
    case pause
    case resume
    /// Start no new instances until `undrain`, ahead of a restart.
    case drain
    case undrain
    /// Cancel the task runs in flight, ahead of a forced restart.
    case cancelTasks = "cancel_tasks"
    case deleteVM = "delete_vm"
    /// The live pipeline (jobs and steps) one VM is running.
    case pipelineDetail = "pipeline_detail"
    /// The output of one step (or job) of that pipeline.
    case pipelineLog = "pipeline_log"
    /// Requeue the fleet's queued jobs (per forge; org scope covers every
    /// repository the token can see).
    case requeueQueuedJobs = "requeue_queued_jobs"
    /// Mark the fleet's queued jobs as skipped (per forge).
    case skipQueuedJobs = "skip_queued_jobs"
    /// "Run next": pin one queued job so the next instance starts for its runtime.
    case pinQueuedJob = "pin_queued_job"
    /// Clear a "run next" pin.
    case unpinQueuedJob = "unpin_queued_job"
    case replaceToken = "replace_token"
    case replaceGiteaToken = "replace_gitea_token"
    case replaceForgejoToken = "replace_forgejo_token"
    /// Swap the token of one named account (multi-account configs).
    case replaceAccountToken = "replace_account_token"
    /// Reload the routing config from disk (the Advanced → Routing tab's edit hook).
    case reloadConfig = "reload_config"
    case logs
    case ping
    /// Start a benchmark run in the background; answers with its run id at once.
    case benchStart = "bench_start"
    /// The progress, partial results and (when finished) report of a benchmark run.
    case benchStatus = "bench_status"
    /// Cancel a running benchmark; it still removes everything it created.
    case benchCancel = "bench_cancel"
    /// The healing agent's policy and journal.
    case healingStatus = "healing_status"
    /// Carry out a healing fix that waits for approval.
    case healingApprove = "healing_approve"
    /// Close a pending or surfaced healing event.
    case healingDismiss = "healing_dismiss"
    /// What the daemon's telemetry pipeline is doing (never any credentials).
    case telemetryStatus = "telemetry_status"
    /// The shared ETA store status (enabled, built, queue-clear estimate).
    case etaStatus = "eta_status"
    /// Clear the ETA store's history (mutating).
    case etaClear = "eta_clear"
    /// Rebuild the ETA store's history from finished-job timings (mutating).
    case etaRebuild = "eta_rebuild"

    /// Methods that change fleet state; the daemon runs them one at a time.
    var mutatesFleet: Bool {
        switch self {
        case .start, .stop, .pause, .resume, .drain, .undrain, .deleteVM, .requeueQueuedJobs, .skipQueuedJobs,
            .pinQueuedJob,
            .unpinQueuedJob,
            .replaceToken, .replaceGiteaToken, .replaceForgejoToken, .replaceAccountToken, .reloadConfig,
            .benchStart, .healingApprove, .healingDismiss, .etaClear, .etaRebuild:
            return true
        case .cancelTasks, .status, .pipelineDetail, .pipelineLog, .logs, .ping, .benchStatus, .benchCancel,
            .healingStatus,
            .telemetryStatus,
            .etaStatus:
            return false
        }
    }
}

/// Payload for `replace_token`: swaps the daemon's PAT without a restart.
struct TokenReplaceRequest: Codable, Sendable, Equatable {
    let pat: String
    init(pat: String) { self.pat = pat }
}

/// Payload for `replace_gitea_token`: swaps the daemon's Gitea access token.
struct GiteaTokenReplaceRequest: Codable, Sendable, Equatable {
    let token: String
    init(token: String) { self.token = token }
}

/// Payload for `replace_forgejo_token`: swaps the daemon's Forgejo access token.
struct ForgejoTokenReplaceRequest: Codable, Sendable, Equatable {
    let token: String
    init(token: String) { self.token = token }
}

/// Payload for `replace_account_token`: swaps one account's token.
struct AccountTokenReplaceRequest: Codable, Sendable, Equatable {
    let account: String
    let token: String
    init(account: String, token: String) {
        self.account = account
        self.token = token
    }
}

/// The answer to `ping`. `protocolVersion`, `version` and `capabilities` are absent from
/// daemons that predate them, so a client decodes them as optionals and an
/// old client (which only checks `ok`) ignores them.
public struct PingReply: Codable, Sendable, Equatable {
    /// The RPC protocol revision this build speaks.
    public static let currentProtocol = 1

    public let pong: Bool
    public let protocolVersion: Int?
    public let version: String?
    /// What this daemon can do: today, the name of every method it serves. A client checks for a method here
    /// instead of comparing versions, and treats a name it does not know as nothing.
    public let capabilities: [String]?

    public init(
        pong: Bool = true, protocolVersion: Int? = Self.currentProtocol, version: String? = kinhinVersion.current,
        capabilities: [String]? = RPCMethod.allCases.map(\.rawValue)
    ) {
        self.pong = pong
        self.protocolVersion = protocolVersion
        self.version = version
        self.capabilities = capabilities
    }

    enum CodingKeys: String, CodingKey {
        case pong
        case protocolVersion = "protocol"
        case version
        case capabilities
    }
}

struct RPCRequest: Codable, Sendable, Equatable {
    let id: Int
    let method: RPCMethod
    let payload: Data?

    init(id: Int, method: RPCMethod, payload: Data? = nil) {
        self.id = id
        self.method = method
        self.payload = payload
    }
}

public struct RPCResponse: Codable, Sendable, Equatable {
    public let id: Int
    public let ok: Bool
    public let payload: Data?
    public let error: String?

    public init(id: Int, ok: Bool, payload: Data? = nil, error: String? = nil) {
        self.id = id
        self.ok = ok
        self.payload = payload
        self.error = error
    }
}

// MARK: - Error

public enum RPCError: LocalizedError {
    case socketCreateFailed
    case bindFailed(String)
    case listenFailed
    case socketPathTooLong
    case permissionsFailed(String)
    case connectionFailed(String)
    case timeout
    case rejected(String)
    case responseTooLarge
    case alreadyServing(String)
    case unsafeSocketPath(String)

    public var errorDescription: String? {
        switch self {
        case .socketCreateFailed: return "could not create unix socket"
        case .bindFailed(let path): return "could not bind socket at \(path) (is another daemon running?)"
        case .listenFailed: return "could not listen on socket"
        case .socketPathTooLong: return "socket path too long"
        case .permissionsFailed(let path): return "could not restrict \(path) to the current user"
        case .connectionFailed(let path): return "could not connect to daemon at \(path) — is `kinhin daemon` running?"
        case .timeout: return "daemon did not answer in time"
        case .rejected(let why): return "daemon rejected the request: \(why)"
        case .responseTooLarge: return "daemon answered with more data than a response may hold"
        case .alreadyServing(let path): return "another daemon is already serving \(path)"
        case .unsafeSocketPath(let path): return "\(path) is not a socket directory or socket owned by this user"
        }
    }
}

// MARK: - ETA

/// The daemon's ETA store status: whether it is enabled, whether the store
/// has been built (history available), and the queue-clear ETA estimate.
public struct ETAStatus: Codable, Sendable, Equatable {
    public let enabled: Bool
    public let storeBuilt: Bool
    public let queueClear: QueueClearETA?
    /// Finished-job samples currently in the store, even below `minSamples`.
    /// Absent from daemons that predate the field.
    public let samples: Int?
    /// Samples needed before an estimate is reported. Absent from older daemons.
    public let minSamples: Int?
    /// Days of finished-job history the store samples. Absent from older daemons.
    public let lookbackDays: Int?
    /// Remaining-time estimates for jobs currently running, keyed by VM and
    /// runner. Absent from older daemons.
    public let runningJobEstimates: [RunningJobETA]?

    public init(
        enabled: Bool, storeBuilt: Bool, queueClear: QueueClearETA?, samples: Int? = nil, minSamples: Int? = nil,
        lookbackDays: Int? = nil, runningJobEstimates: [RunningJobETA]? = nil
    ) {
        self.enabled = enabled
        self.storeBuilt = storeBuilt
        self.queueClear = queueClear
        self.samples = samples
        self.minSamples = minSamples
        self.lookbackDays = lookbackDays
        self.runningJobEstimates = runningJobEstimates
    }
}

/// The queue-clear ETA estimate: effective job capacity, current queue depth,
/// and the estimated wall-clock seconds to drain the queue. The estimate uses
/// each runtime's own finished-job samples and job slots and accounts for jobs
/// already running.
public struct QueueClearETA: Codable, Sendable, Equatable {
    /// Finished-job samples backing the estimate, or nil when the store is not
    /// usable yet (not enough samples).
    public let samples: Int
    public let typicalDurationSeconds: Double?
    public let medianDurationSeconds: Double?
    public let queueDepth: Int
    public let effectiveJobCapacity: Int
    /// Estimated seconds to clear the current queue at the current capacity,
    /// nil when the store has too few samples for a usable estimate.
    public let estimatedClearSeconds: Double?
    /// How much to trust the estimate, from sample spread, recency and runtime
    /// mix. Absent from daemons that predate the field.
    public let confidence: ETAConfidence?
    /// Per-job estimates for the queued entries in `FleetStatus.queuedJobs`,
    /// keyed by each entry's `id`. Absent from older daemons.
    public let jobEstimates: [QueueJobETA]?

    public init(
        samples: Int,
        typicalDurationSeconds: Double?,
        medianDurationSeconds: Double?,
        queueDepth: Int,
        effectiveJobCapacity: Int,
        estimatedClearSeconds: Double?,
        confidence: ETAConfidence? = nil,
        jobEstimates: [QueueJobETA]? = nil
    ) {
        self.samples = samples
        self.typicalDurationSeconds = typicalDurationSeconds
        self.medianDurationSeconds = medianDurationSeconds
        self.queueDepth = queueDepth
        self.effectiveJobCapacity = effectiveJobCapacity
        self.estimatedClearSeconds = estimatedClearSeconds
        self.confidence = confidence
        self.jobEstimates = jobEstimates
    }
}

/// One queued job's ETA, identified by the queued entry's id.
public struct QueueJobETA: Codable, Sendable, Equatable {
    public let id: String?
    /// Estimated seconds from now until the job finishes.
    public let estimatedFinishSeconds: Double?

    public init(id: String?, estimatedFinishSeconds: Double?) {
        self.id = id
        self.estimatedFinishSeconds = estimatedFinishSeconds
    }
}

/// One running job's remaining-time estimate, keyed by the VM and runner that holds it.
public struct RunningJobETA: Codable, Sendable, Equatable {
    public let vm: String
    public let runner: String
    public let estimatedRemainingSeconds: Double?

    public init(vm: String, runner: String, estimatedRemainingSeconds: Double?) {
        self.vm = vm
        self.runner = runner
        self.estimatedRemainingSeconds = estimatedRemainingSeconds
    }
}

/// Request carried by `eta_clear` and `eta_rebuild` (no payload today; kept
/// as a typed container so callers encode a real body and the daemon decodes a
/// real type).
public struct ETAStoreRequest: Codable, Sendable, Equatable {
    public init() {}
}

/// Answer to `eta_rebuild`: whether the store is enabled and whether it was
/// rebuilt from the engine's captured finished-job timings. `rebuilt` is false
/// when the engine has nothing to rebuild from, for example right after a
/// restart.
public struct ETARebuildReply: Codable, Sendable, Equatable {
    public let enabled: Bool
    public let rebuilt: Bool

    public init(enabled: Bool, rebuilt: Bool) {
        self.enabled = enabled
        self.rebuilt = rebuilt
    }
}

// MARK: - Paths

public enum RPCPaths {
    /// Daemon listens on this unix socket.
    public static var socket: URL {
        Paths.appSupport.appendingPathComponent("daemon.sock")
    }
}
