import Foundation

// Wire models for the Gitea actions API and the error surface of its client.

/// A runner registered on a Gitea instance (unified actions-runner API shape).
public struct GiteaRunner: Codable, Sendable, Equatable {
    public let id: Int
    public let name: String
    public let status: String?
    /// Whether the runner is executing a job. Gitea (probed on 1.24) reports a working runner as
    /// `status: "online"` with `busy: true`; `status` itself never says "busy". Forgejo (probed on 15.0) sends no
    /// `busy` at all: a working runner is `status: "active"`, a waiting one `"idle"`.
    public let busy: Bool?

    /// Executing a job, by either signal.
    public var isBusy: Bool { busy ?? (status == "busy" || status == "active") }

    enum CodingKeys: String, CodingKey {
        case id, name, status, busy
    }
}

/// One entry of the instance's task queue (`/actions/tasks`). Field shapes
/// vary across Gitea versions, so decoding is defensive: anything that can
/// be missing is optional, and an entry with no usable name still yields a
/// count (the engine degrades attribution, never demand).
public struct GiteaTask: Sendable, Equatable {
    public let id: Int?
    /// Task or workflow name ("build", "Nightly / build"); nil when the
    /// entry's name fields are absent.
    public let name: String?
    /// `owner/name` of the repository the task belongs to, when the instance
    /// exposes attribution (repo-scoped queues may not).
    public let repository: String?
    /// Raw status string ("waiting", "running").
    public let status: String?
    /// The runner (→ VM) executing the task; running tasks only.
    public let runnerName: String?
    /// Branch/tag and commit the task runs at, when the instance reports them.
    public let ref: String?
    public let sha: String?
    /// The run's page, its display title and number, and when it started,
    /// when the instance reports them.
    let url: String?
    let title: String?
    let runNumber: Int?
    let startedAt: String?
    /// When the task was created, and when the instance last touched it (its end, once it has finished).
    let createdAt: String?
    let updatedAt: String?

    public init(
        id: Int?, name: String?, repository: String?, status: String?, runnerName: String? = nil, ref: String? = nil,
        sha: String? = nil, url: String? = nil, title: String? = nil, runNumber: Int? = nil,
        startedAt: String? = nil, createdAt: String? = nil, updatedAt: String? = nil
    ) {
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.url = url
        self.title = title
        self.runNumber = runNumber
        self.startedAt = startedAt
        self.id = id
        self.name = name
        self.repository = repository
        self.status = status
        self.runnerName = runnerName
        self.ref = ref
        self.sha = sha
    }
}

extension GiteaTask {
    /// The identifiers and provider timestamps of this task, for telemetry; nil when the entry has no id to read
    /// the verdict by. The run number stands for the run, the task id for the job.
    var correlation: JobCorrelation? {
        guard let id else { return nil }
        return JobCorrelation(
            runID: runNumber.map(String.init), jobID: String(id), jobName: name, repository: repository,
            enqueuedAt: PipelineParsing.date(createdAt), startedAt: PipelineParsing.date(startedAt))
    }
}

/// Gitea-specific failures (Forgejo included). The HTTP-shaped API errors
/// (401/403/404/5xx, decoding) come from the shared transport as
/// `ForgeAPIError`.
enum GiteaError: LocalizedError, Equatable {
    case invalidInstance(String)

    var errorDescription: String? {
        switch self {
        case .invalidInstance(let url):
            return "invalid Gitea instance URL: \(url) — use https://gitea.example.com (no /api suffix)"
        }
    }
}
