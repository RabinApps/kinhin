import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - Buildkite adapter

/// Forge implementation for Buildkite clusters.
///
/// A `strict` runner registers with a job acquisition token instead
/// (`BuildkiteForge+Acquisition`). Other agents register with a cluster agent token, created when the forge is
/// built (Buildkite only reveals a token's value on creation). The token's
/// description names this process (`kinhin: <account> @ <host>/<pid>`), so a
/// second engine or host never revokes it; a build revokes only tokens left
/// by dead processes of this account on this host. Each agent runs with
/// `--disconnect-after-job`, and the agent list only reports connected
/// agents, so the GitHub-style "every runner came and went" watch applies.
///
/// Jobs pick agents by agent query rules (`queue=…`, `os=…`): a job is
/// kinhin's demand when the account's labels, used as the agents' tags,
/// satisfy every rule. A runtime marker (`kinhin-docker`) is carried as the
/// `kinhin-runtime=docker` tag/rule, mapped back to the marker for routing.
/// Demand and running attribution come from the
/// organization's active builds, narrowed to the cluster where the API says.
/// The tags are the account's own `labels:` (never the fleet's), so a hot
/// reload leaves the forge as it is (`relabeled` keeps the default).
struct BuildkiteForge: Forge {
    let id: ForgeID = .buildkite
    let name = "buildkite"
    let account: String
    let credentials: ForgeCredentials
    /// The agents' tags, `key=value` (they include `queue=…`).
    let labels: [String]
    let registration: ForgeRegistration = .sharedLongLived
    let exitSemantics: ForgeExitSemantics = .deregisters
    let client: BuildkiteClient
    let cluster: BuildkiteCluster
    /// The key of the cluster's default queue.
    let defaultQueue: String
    /// The cluster agent token captured at construction.
    let agentToken: String
    /// Every instance's exit watch lists agents each second; share the list.
    let agentList: SharedListCache<BuildkiteAgent>
    /// Queued and running jobs, and the pipeline detail, all come from one
    /// builds read per poll.
    let buildList: SharedListCache<BuildkiteBuild>
    /// The jobs reserved for `strict` runners (`BuildkiteForge+Acquisition`).
    let jobClaims: BuildkiteJobClaims

    /// `job_resources:` is on: an agent for a job's size carries it as tags (`kinhin-cpu=8`), so such rules are the
    /// fleet's to satisfy.
    var servesSizes = false

    /// Labels for an account that sets none: the `kinhin` queue.
    static let defaultLabels = ["queue=kinhin"]

    init(
        credentials: ForgeCredentials, labels: [String], client: BuildkiteClient, cluster: BuildkiteCluster,
        agentToken: String, account: String = "buildkite", listTTL: TimeInterval = 3,
        host: String = ProcessInfo.processInfo.hostName, defaultQueue: String = "default"
    ) {
        self.defaultQueue = defaultQueue
        self.account = account
        self.credentials = credentials
        self.labels = labels
        self.client = client
        self.cluster = cluster
        self.agentToken = agentToken
        self.agentList = SharedListCache(ttl: listTTL)
        self.buildList = SharedListCache(ttl: listTTL)
        self.jobClaims = BuildkiteJobClaims(
            client: BuildkiteStacksClient(agentToken: agentToken, session: client.transport.session),
            keyPrefix: "kinhin-\(account)-\(host)", pageTTL: listTTL)
    }

    /// Builds the forge: checks the token's scopes, resolves the cluster and
    /// the queue the agents will join, and creates this process's agent token
    /// after revoking the ones dead processes of this account left on this
    /// host (registered agents keep their own session tokens).
    static func make(
        credentials: BuildkiteCredentials, labels: [String], account: String = "buildkite", session: URLSession? = nil,
        host: String = ProcessInfo.processInfo.hostName, processID: Int32 = ProcessInfo.processInfo.processIdentifier,
        isProcessAlive: @Sendable (Int32) -> Bool = { kill($0, 0) == 0 || errno != ESRCH }
    ) async throws -> BuildkiteForge {
        let client = BuildkiteClient(credentials: credentials, session: session)
        try await client.verifyScopes()
        let cluster = try await client.resolveCluster()
        // A queue that does not exist leaves every agent connected to nothing
        // and every job waiting: refuse it here, with the queues that exist.
        let listed = try await client.queues(cluster: cluster)
        let defaultQueue = listed.first { $0.id == cluster.defaultQueueID }?.key ?? "default"
        let queue = queueKey(labels: labels, default: defaultQueue)
        let queues = listed.map(\.key)
        guard queues.contains(queue) else {
            throw BuildkiteError.queueNotFound(cluster: cluster.name, queue: queue, available: queues)
        }
        let description = agentTokenDescription(account: account, host: host, processID: processID)
        for stale in try await client.agentTokens(cluster: cluster) {
            guard
                let owner = tokenOwner(description: stale.description, account: account),
                owner.host == host, owner.processID != processID, !isProcessAlive(owner.processID)
            else { continue }
            await bestEffortAsync("buildkite", "revoking the agent token left by process \(owner.processID)") {
                try await client.deleteAgentToken(cluster: cluster, id: stale.id)
            }
        }
        let token = try await client.createAgentToken(cluster: cluster, description: description)
        return BuildkiteForge(
            credentials: ForgeCredentials(forge: .buildkite, token: credentials.token, scope: credentials.scope),
            labels: labels, client: client, cluster: cluster, agentToken: token.token ?? "", account: account,
            host: host, defaultQueue: defaultQueue)
    }

    /// How kinhin names its agent tokens: unique per process, so two engines
    /// (or hosts) sharing an account never revoke each other's token.
    static func agentTokenDescription(account: String, host: String, processID: Int32) -> String {
        "kinhin: \(account) @ \(host)/\(processID)"
    }

    /// The host and process a token description of `account` names; nil for
    /// anything else (another account, another tool, the pre-per-process
    /// `kinhin: <account>` form, which is left alone).
    static func tokenOwner(description: String?, account: String) -> (host: String, processID: Int32)? {
        let prefix = "kinhin: \(account) @ "
        guard let description, description.hasPrefix(prefix) else { return nil }
        let owner = description.dropFirst(prefix.count)
        guard let slash = owner.lastIndex(of: "/"), let pid = Int32(owner[owner.index(after: slash)...]),
            owner.startIndex < slash
        else { return nil }
        return (String(owner[..<slash]), pid)
    }

    /// The queue the agents join: the `queue=` tag, else the cluster's default queue.
    static func queueKey(labels: [String], default defaultQueue: String = "default") -> String {
        labels.compactMap(split).last { $0.key == "queue" }?.value ?? defaultQueue
    }

    // MARK: - Runtime marker tag

    /// The tag key a pool's runtime marker travels as.
    static let runtimeTagKey = "kinhin-runtime"

    /// `kinhin-docker` → `kinhin-runtime=docker`; nil for any other label.
    static func runtimeTag(forMarker label: String) -> String? {
        guard ["kinhin-docker", "kinhin-container", "kinhin-host"].contains(label) else { return nil }
        return "\(runtimeTagKey)=\(label.dropFirst("kinhin-".count))"
    }

    /// A job's rules as routing labels: `kinhin-runtime=docker` becomes the
    /// `kinhin-docker` marker the router looks for; other rules pass through.
    static func routingLabels(rules: [String]) -> [String] {
        rules.map { rule in
            guard let pair = split(rule), pair.key == runtimeTagKey, !pair.value.isEmpty else { return rule }
            return "kinhin-\(pair.value)"
        }
    }

    /// Pipelines across the organization feed one cluster.
    var attributesByRepo: Bool { true }

    /// Agents need no URL: the agent binary talks to Buildkite's agent API.
    func registrationURL() -> String {
        "https://agent.buildkite.com/v3"
    }

    func mintRegistrationToken() async throws -> String {
        agentToken
    }

    func runners() async throws -> [ForgeRunner] {
        try await agentList.elements { try await client.listAgents() }.map { agent in
            ForgeRunner(id: agent.id, name: agent.name, busy: agent.busy, online: agent.connectionState == "connected")
        }
    }

    func deleteRunner(id: String) async throws {
        defer { agentList.invalidate() }
        try await client.stopAgent(id: id)
    }

    /// A job reserved for one of our runners still waits until that runner acquires it; one reserved by another
    /// stack is not ours to run.
    func queuedJobs() async throws -> [ForgeJob] {
        let held = await jobClaims.held()
        return try await jobs().filter {
            ($0.isQueued || ($0.state == "reserved" && held.contains($0.id))) && isOurs($0)
        }
        .map {
            ForgeJob(
                name: $0.name, runnerName: nil, repository: $0.pipeline,
                labels: Self.routingLabels(rules: $0.agentQueryRules), correlation: $0.correlation)
        }
    }

    func runningJobs() async throws -> [ForgeJob] {
        try await jobs().filter { $0.isRunning && $0.agentName != nil && isOurs($0) }.map {
            ForgeJob(
                name: $0.name, runnerName: $0.agentName, repository: $0.pipeline,
                labels: Self.routingLabels(rules: $0.agentQueryRules), correlation: $0.correlation)
        }
    }

    /// Recent successful script jobs of this cluster from passed builds
    /// finished since `since`, newest first, at most `limit`. Buildkite
    /// exposes jobs, not steps within a job, so the outcomes carry no steps.
    func finishedJobs(since: Date, limit: Int) async throws -> [ForgeFinishedJob]? {
        guard limit > 0 else { return [] }
        let builds = try await client.finishedBuilds(since: since)
        var found: [ForgeFinishedJob] = []
        var seen = Set<String>()
        for build in builds {
            let pipeline = build.pipeline.slug
            for job in build.jobs where job.type == "script" {
                if let clusterID = job.clusterID, clusterID != cluster.id { continue }
                guard let state = job.state,
                    JobOutcome.result(buildkiteState: state, exitStatus: job.exitStatus) == .success,
                    let startedAt = PipelineParsing.date(job.startedAt),
                    let completedAt = PipelineParsing.date(job.finishedAt),
                    completedAt >= since,
                    seen.insert(job.id).inserted
                else { continue }
                let correlation = JobCorrelation(
                    runID: build.number.map(String.init), jobID: job.id, workflow: pipeline,
                    jobName: job.name ?? job.id, repository: pipeline,
                    enqueuedAt: PipelineParsing.date(job.runnableAt) ?? PipelineParsing.date(job.createdAt),
                    startedAt: startedAt, completedAt: completedAt)
                found.append(
                    ForgeFinishedJob(
                        correlation: correlation,
                        outcome: JobOutcome(result: .success, startedAt: startedAt, completedAt: completedAt)))
            }
        }
        found.sort { ($0.outcome.completedAt ?? .distantPast) > ($1.outcome.completedAt ?? .distantPast) }
        return Array(found.prefix(limit))
    }

    /// The finished job's verdict and times, read from its build. Buildkite exposes jobs, not steps within a job.
    func jobOutcome(for correlation: JobCorrelation) async throws -> JobOutcome? {
        guard let jobID = correlation.jobID, let pipeline = correlation.repository,
            let number = correlation.runID.flatMap(Int.init)
        else { return nil }
        let build = try await client.build(pipeline: pipeline, number: number)
        guard let job = build.jobs.first(where: { $0.id == jobID }) else { return nil }
        guard JobOutcome.isFinished(buildkiteState: job.state) else { return JobOutcome() }
        return JobOutcome(
            result: JobOutcome.result(buildkiteState: job.state, exitStatus: job.exitStatus),
            startedAt: PipelineParsing.date(job.startedAt), completedAt: PipelineParsing.date(job.finishedAt))
    }

    /// The build whose job `runnerName`'s agent is running, with every script
    /// job of the build. Buildkite's API exposes jobs, not steps within a job.
    func pipelineDetail(runnerName: String, repository: String?) async throws -> PipelineDetail? {
        let builds = try await buildList.elements { try await client.activeBuilds() }
        guard
            let build = builds.first(where: { build in
                build.jobs.contains { $0.type == "script" && $0.agent?.name == runnerName && $0.state == "running" }
            })
        else { return nil }
        let scripts = build.jobs.filter { $0.type == "script" }
        let mapped = scripts.map { job in
            PipelineJob(
                id: job.id, name: job.name ?? job.id, state: Self.state(job.state),
                startedAt: PipelineParsing.date(job.startedAt), finishedAt: PipelineParsing.date(job.finishedAt),
                url: job.webURL, isCurrent: job.agent?.name == runnerName,
                logRef: build.number.map { "\(build.pipeline.slug)|\($0)|\(job.id)" })
        }
        let number = build.number.map { " #\($0)" } ?? ""
        return PipelineDetail(
            forge: .buildkite, title: "\(build.pipeline.name ?? build.pipeline.slug)\(number)",
            repository: build.pipeline.slug, ref: build.branch, sha: build.commit, url: build.webURL,
            state: Self.state(build.state), startedAt: PipelineParsing.date(build.startedAt), jobs: mapped,
            granularity: .job)
    }

    /// A job's log; Buildkite has no steps below a job, so `step` is ignored.
    func pipelineLog(job: PipelineJob, step: PipelineStep?) async throws -> PipelineLog? {
        let parts = job.logRef?.split(separator: "|", omittingEmptySubsequences: false).map(String.init) ?? []
        guard parts.count == 3, let build = Int(parts[1]) else { return nil }
        let raw = try await client.jobLog(pipeline: parts[0], build: build, job: parts[2])
        let (text, truncated) = PipelineLogText.clean(raw)
        return PipelineLog(text: text, scope: .job, truncated: truncated)
    }

    static func state(_ state: String?) -> PipelineStepState {
        switch state ?? "" {
        case "running", "failing", "canceling": return .running
        case "passed", "finished": return .succeeded
        case "failed", "timed_out", "expired": return .failed
        case "canceled": return .cancelled
        case "skipped", "broken", "not_run", "blocked": return .skipped
        default: return .pending  // scheduled, assigned, accepted, waiting, limited
        }
    }

    func jobs() async throws -> [BuildkiteJob] {
        try await BuildkiteClient.scriptJobs(of: buildList.elements { try await client.activeBuilds() })
    }

    /// A job is this fleet's when it is not in another cluster and the
    /// account's labels satisfy its agent query rules. A `kinhin-runtime`
    /// rule is the pool's to satisfy (the router picks it), not the account's, and so is a size.
    func isOurs(_ job: BuildkiteJob) -> Bool {
        if let clusterID = job.clusterID, clusterID != cluster.id { return false }
        let rules = job.agentQueryRules.filter { rule in
            Self.split(rule)?.key != Self.runtimeTagKey && !(servesSizes && JobResources.isSizeLabel(rule))
        }
        return Self.tags(labels, satisfy: rules, defaultQueue: defaultQueue)
    }

    // MARK: - Agent query rules

    /// Whether agents tagged `tags` (`key=value`) can take a job with these
    /// rules. Every rule must match a tag with the same key; `*` in a rule's
    /// value is a wildcard. A job without a `queue` rule targets the cluster's default queue, which agents without a
    /// `queue` tag join.
    static func tags(_ tags: [String], satisfy rules: [String], defaultQueue: String = "default") -> Bool {
        var values: [String: String] = ["queue": defaultQueue]
        for tag in tags {
            guard let (key, value) = split(tag) else { continue }
            values[key] = value
        }
        var required = rules.compactMap(split)
        if !required.contains(where: { $0.key == "queue" }) {
            required.append((key: "queue", value: defaultQueue))
        }
        return required.allSatisfy { rule in
            guard let value = values[rule.key] else { return false }
            return matches(value, pattern: rule.value)
        }
    }

    /// `key=value` → its parts; nil for a malformed tag or rule.
    static func split(_ pair: String) -> (key: String, value: String)? {
        guard let equals = pair.firstIndex(of: "=") else { return nil }
        let key = pair[..<equals].trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty else { return nil }
        return (key, pair[pair.index(after: equals)...].trimmingCharacters(in: .whitespaces))
    }

    /// Glob match where `*` stands for any run of characters.
    static func matches(_ value: String, pattern: String) -> Bool {
        guard pattern.contains("*") else { return value == pattern }
        let parts = pattern.split(separator: "*", omittingEmptySubsequences: false).map(String.init)
        var rest = Substring(value)
        for (index, part) in parts.enumerated() {
            if index == 0 {
                guard rest.hasPrefix(part) else { return false }
                rest = rest.dropFirst(part.count)
            } else if index == parts.count - 1 {
                return part.isEmpty || rest.hasSuffix(part)
            } else if let range = rest.range(of: part) {
                rest = rest[range.upperBound...]
            } else {
                return false
            }
        }
        return true
    }
}
