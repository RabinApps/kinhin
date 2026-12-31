import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - Client

/// What the fleet needs from GitHub's REST API (real client: `GitHubClient`).
public protocol GitHubServing: Sendable {
    /// The URL the VM's `config.sh --url` must use for this scope
    /// (organizations register at github.com/<org>).
    var configureURL: String { get }
    func fetchRegistrationToken() async throws -> RegistrationToken
    func listRunners() async throws -> [GHRunner]
    func deleteRunner(id: Int) async throws
    func queuedJobs(matching labels: Set<String>) async throws -> [QueuedJob]
    func runningJobs(matching labels: Set<String>) async throws -> [RunningJob]
    /// Cancel the queued workflow runs `ids`. False when a run was left alone (no longer queued, or a job in it is
    /// running); a request GitHub rejects throws.
    func cancelWorkflowRun(ids: [Int]) async throws -> Bool
    /// Skip the queued workflow runs `ids` (their jobs are dropped). GitHub can only cancel a run, so this cancels it.
    /// Same result and errors as `cancelWorkflowRun`.
    func skipWorkflowRun(ids: [Int]) async throws -> Bool
    /// Cancel the queued workflow runs `ids`, wait for each to stop, then rerun it so its jobs queue afresh. Same
    /// result as `cancelWorkflowRun`; a run still cancelling after a bounded wait throws.
    func requeueWorkflowRun(ids: [Int]) async throws -> Bool
    /// The API budget the last response reported; nil when unknown.
    var rateLimit: ForgeRateLimit? { get }
    /// `.kinhin.yml` of `repository` at `ref` (nil = default branch), or nil
    /// when the repository has none.
    func projectFile(repository: String, ref: String?) async throws -> Data?
    /// The in-progress job `runnerName` is executing, with its steps.
    func pipelineDetail(runnerName: String) async throws -> PipelineDetail?
    /// The raw log of one job (`owner/name`, job id) so far; nil when the
    /// client can't read logs.
    func jobLog(repository: String, jobID: Int) async throws -> String?
    /// One job's verdict, times and steps; nil when it can't be read. `repository` is `owner/name`, nil for a
    /// repository-scoped client (its own repository).
    func jobOutcome(repository: String?, jobID: Int) async throws -> JobOutcome?
    /// The names among `names` whose job ran to completion in a recent run: a runner that finished its one job and
    /// deregistered before any poll saw it busy.
    func runnersFinished(among names: [String]) async throws -> Set<String>
    /// Recent completed jobs finished since `since`, newest first, at most `limit`, for rebuilding ETA history.
    func finishedJobs(since: Date, limit: Int) async throws -> [ForgeFinishedJob]?
}

extension GitHubServing {
    public var rateLimit: ForgeRateLimit? { nil }
    public func pipelineDetail(runnerName: String) async throws -> PipelineDetail? { nil }
    public func jobLog(repository: String, jobID: Int) async throws -> String? { nil }
    public func jobOutcome(repository: String?, jobID: Int) async throws -> JobOutcome? { nil }
    public func runnersFinished(among names: [String]) async throws -> Set<String> { [] }
    public func finishedJobs(since: Date, limit: Int) async throws -> [ForgeFinishedJob]? { nil }
    public func projectFile(repository: String, ref: String?) async throws -> Data? { nil }
}

public struct GitHubClient: GitHubServing {
    let credentials: GitHubCredentials
    let session: URLSession
    /// The retry policy for every request (tests shorten the waits).
    var retryPolicy = ForgeRetryPolicy(retries: 3)
    /// The most of one job's log read (`jobLog`); tests lower it.
    var maxLogBytes = GitHubClient.defaultMaxLogBytes
    /// How long a requeue waits between reads of a run it cancelled, and how many reads it makes before giving up
    /// (`queueActionTimedOut`); tests shorten both.
    var cancelPollInterval = Duration.seconds(2)
    var maxCancelPolls = 30

    public var configureURL: String { credentials.configureURL }

    /// The scope's runner list, shared briefly: every live instance's exit
    /// watch lists runners each second, and the fleet must cost one call per
    /// few seconds, not one per instance per second.
    let runnerCache = SharedListCache<GHRunner>(ttl: 3)
    /// Repositories read in per-repository fallback mode. Two runs reads per
    /// poll would otherwise re-list the scope's repositories each time; new
    /// repositories are picked up within this TTL.
    let scopeRepoCache = SharedListCache<String>(ttl: 300)
    /// ETags of recent reads, so unchanged polls come back as free 304s.
    let conditionalGets = ConditionalGetCache()
    let rateLimits = RateLimitBox()

    public var rateLimit: ForgeRateLimit? { rateLimits.current }

    /// Fan-out bounds per poll, same safety bound as the jobs loops: at most
    /// this many repositories and workflow runs are read per poll when the
    /// per-repository fallback is active.
    var maxReposPerPoll: Int { 20 }
    var maxRunsPerPoll: Int { 50 }

    public init(credentials: GitHubCredentials, session: URLSession? = nil) {
        self.credentials = credentials
        self.session = ForgeHTTP.session(session)
    }

    // MARK: - Plumbing

    /// A GitHub owner or repository name: letters, digits, `.`, `_`, `-`, and
    /// never `.`/`..` (the scope is spliced into the request path).
    static func isValidScopeSegment(_ segment: Substring) -> Bool {
        !segment.isEmpty && segment != "." && segment != ".."
            && segment.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-") }
    }

    /// An "owner/repo" name safe to splice into a request path: exactly two valid segments.
    static func isValidRepositoryName(_ name: String) -> Bool {
        let segments = name.split(separator: "/", omittingEmptySubsequences: false)
        return segments.count == 2 && segments.allSatisfy(isValidScopeSegment)
    }

    func request(method: String, path: String, body: Data? = nil) throws -> URLRequest {
        let segments = credentials.scope.split(separator: "/")
        // A scope-less client is only for token-level calls (listing the repos
        // the token can see during onboarding); everything else needs a scope.
        let tokenLevel = credentials.scope.isEmpty && path.hasPrefix("/user/")
        guard
            tokenLevel
                || ((segments.count == 1 || segments.count == 2)
                    && segments.allSatisfy(Self.isValidScopeSegment))
        else {
            throw GitHubError.http(0, "invalid scope spec \(credentials.scope) — use 'owner/name' or an org name")
        }
        let apiBase = credentials.apiBase
        guard let url = URL(string: apiBase + path) else {
            throw GitHubError.http(0, "invalid request path \(path)")
        }
        // GHES instances answer on `<host>/api/v3`; pagination and any
        // redirect targets must stay on that host (the shared
        // `ForgeHTTP.allowsRedirect` rule already enforces same-host
        // redirects and blocks https→http downgrades).
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.httpBody = body
        req.setValue("Bearer \(credentials.token)", forHTTPHeaderField: "Authorization")
        GitHubAPI.apply(to: &req)
        return req
    }

    /// Execute under the shared `ForgeRetryPolicy`: network errors, 5xx and real
    /// rate limits (429, or a 403 carrying `Retry-After` / a spent budget) are
    /// retried; a plain 403 is a permissions error and surfaces at once.
    /// GETs revalidate against `conditionalGets`: a 304 returns the cached
    /// body, so callers never see the difference.
    func send(_ req: URLRequest, retries: Int? = nil, maxBytes: Int? = nil) async throws -> (Data, HTTPURLResponse) {
        var request = req
        var policy = retryPolicy
        if let retries { policy.retries = retries }
        let limit = min(maxBytes ?? ForgeHTTP.maxResponseBytes, ForgeHTTP.maxResponseBytes)
        let conditionalKey = request.httpMethod == "GET" ? request.url?.absoluteString : nil
        if let conditionalKey, let etag = conditionalGets.etag(for: conditionalKey) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        return try await policy.run { () async throws -> ForgeRetryPolicy.Attempt<(Data, HTTPURLResponse)> in
            let (data, response): (Data, URLResponse)
            do {
                (data, response) = try await session.boundedData(for: request, maxBytes: limit)
            } catch let error where ForgeHTTP.isTransientNetworkError(error) {
                ForgeRequestMetrics.record(forge: .github, status: nil)
                return .retry(GitHubError.http(0, error.localizedDescription), after: nil)
            }
            guard let http = response as? HTTPURLResponse else {
                return .retry(GitHubError.http(0, "non-HTTP response"), after: nil)
            }
            ForgeRequestMetrics.record(forge: .github, status: http.statusCode)
            if let limit = ForgeRateLimit(headers: http) { rateLimits.record(limit) }
            if (200...299).contains(http.statusCode) {
                if let conditionalKey, let etag = http.value(forHTTPHeaderField: "ETag") {
                    conditionalGets.store(url: conditionalKey, etag: etag, body: data)
                }
                return .done((data, http))
            }
            if http.statusCode == 304 {
                if let conditionalKey, let body = conditionalGets.body(for: conditionalKey) {
                    return .done((body, http))
                }
                // The cached body was evicted mid-flight: read it afresh.
                request.setValue(nil, forHTTPHeaderField: "If-None-Match")
                return .retry(GitHubError.http(304, "not modified, but no cached body"), after: nil)
            }
            let failure = GitHubError.from(http, body: data, path: request.url?.path ?? "resource")
            if case .retry(let after) = policy.verdict(for: http) { return .retry(failure, after: after) }
            throw failure
        }
    }

    // MARK: - API

    public func fetchRegistrationToken() async throws -> RegistrationToken {
        let req = try request(method: "POST", path: "\(credentials.actionsBase)/runners/registration-token")
        let (data, _) = try await send(req)
        do {
            let decoded = try JSONDecoder.registrationDate.decode(RegistrationTokenResponse.self, from: data)
            return RegistrationToken(token: decoded.token, expiresAt: decoded.expires_at)
        } catch {
            throw GitHubError.decoding("registration-token: \(error.localizedDescription)")
        }
    }

    struct RegistrationTokenResponse: Codable {
        let token: String
        let expires_at: Date
    }

    /// Repos the token can see, for the onboarding/Config repo pickers.
    /// An empty scope lists everything the token can access; repo scopes
    /// list siblings of that repo; org scopes list the org's repos. Actions-enabled repos sort first, then by name.
    public func listRepositories() async throws -> [RepoRef] {
        var refs: [RepoRef] = []
        for page in 1...ForgePagination.maxPages {
            let path: String
            if credentials.scope.isEmpty {
                // No scope yet (onboarding): list every repo the token can
                // see — its own, collaborator, and org repos.
                path =
                    "/user/repos?per_page=100&page=\(page)&sort=full_name&affiliation=owner,collaborator,organization_member"
            } else if credentials.isOrgScope {
                path = "/orgs/\(credentials.scope)/repos?per_page=100&page=\(page)"
            } else {
                path = "/users/\(credentials.owner)/repos?per_page=100&page=\(page)&sort=full_name"
            }
            let req = try request(method: "GET", path: path)
            let (data, _) = try await send(req)
            struct GHRepo: Decodable {
                let full_name: String
                let isPrivate: Bool
                let has_actions: Bool?

                init(from decoder: Decoder) throws {
                    let c = try decoder.container(keyedBy: CodingKeys.self)
                    full_name = try c.decode(String.self, forKey: .full_name)
                    isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
                    has_actions = try c.decodeIfPresent(Bool.self, forKey: .has_actions)
                }

                enum CodingKeys: String, CodingKey {
                    case full_name
                    case isPrivate = "private"
                    case has_actions
                }
            }
            let batch: [GHRepo]
            do { batch = try JSONDecoder().decode([GHRepo].self, from: data) } catch {
                throw GitHubError.decoding("repos: \(error.localizedDescription)")
            }
            refs.append(
                contentsOf: batch.map {
                    RepoRef(fullName: $0.full_name, isPrivate: $0.isPrivate, hasActionsEnabled: $0.has_actions)
                })
            if batch.count < 100 { break }
        }
        return refs.sorted {
            if ($0.hasActionsEnabled ?? true) != ($1.hasActionsEnabled ?? true) {
                return $0.hasActionsEnabled ?? true
            }
            return $0.fullName.localizedCaseInsensitiveCompare($1.fullName) == .orderedAscending
        }
    }

    public func listRunners() async throws -> [GHRunner] {
        try await runnerCache.elements(fetch: fetchRunners)
    }

    func fetchRunners() async throws -> [GHRunner] {
        var all: [GHRunner] = []
        for page in 1...ForgePagination.maxPages {
            let req = try request(method: "GET", path: "\(credentials.actionsBase)/runners?per_page=100&page=\(page)")
            let (data, _) = try await send(req)
            do {
                let decoded = try JSONDecoder().decode(RunnerListResponse.self, from: data)
                all.append(contentsOf: decoded.runners)
                let totalPages = ForgePagination.pageCount(total: decoded.total_count, perPage: 100)
                if page >= totalPages || decoded.runners.isEmpty { break }
            } catch {
                throw GitHubError.decoding("runners: \(error.localizedDescription)")
            }
        }
        return all
    }

    struct RunnerListResponse: Codable {
        let total_count: Int
        let runners: [GHRunner]
    }

    public func deleteRunner(id: Int) async throws {
        let req = try request(method: "DELETE", path: "\(credentials.actionsBase)/runners/\(id)")
        defer { runnerCache.invalidate() }  // the deleted runner must drop out of the next list
        _ = try await send(req)
    }

    /// Per-run/per-repository reads in flight at once (bounded: GitHub's
    /// secondary rate limits punish bursts).
    var maxConcurrentReads: Int { 5 }

    /// Fetch the queued and in-progress workflow runs, then their jobs,
    /// filtering client-side to queued jobs whose label set is a superset of
    /// the fleet's labels. GitHub marks a run `in_progress` as soon as any
    /// job in it starts or is skipped, while sibling jobs still waiting for a
    /// runner stay `queued`, so `status=queued` alone would miss them. The
    /// per-run job reads run concurrently; the result keeps run order
    /// (queued runs first), with each run read once.
    public func queuedJobs(matching labels: Set<String>) async throws -> [QueuedJob] {
        async let queuedRuns = fetchRuns(status: "queued")
        async let activeRuns = fetchRuns(status: "in_progress")
        let (queued, active) = try await (queuedRuns, activeRuns)
        let runs = Self.selectRuns(queued: queued, active: active, limit: maxRunsPerPoll)
        let perRun = try await boundedMap(runs, limit: maxConcurrentReads) { run in
            try await self.fetchJobs(runID: run.id, repository: run.scopedRepository)
        }
        var jobs: [QueuedJob] = []
        for (run, runJobs) in zip(runs, perRun) {
            for job in runJobs where job.status == "queued" {
                let jobLabels = Set(job.labels ?? [])
                if labels.isSubset(of: jobLabels) {
                    jobs.append(
                        QueuedJob(
                            runID: run.id, jobID: job.id, name: job.name,
                            labels: jobLabels.sorted(), repository: run.attributedRepository,
                            ref: run.ref, sha: run.sha, isFork: run.isFork, forkKnown: run.forkKnown,
                            correlation: job.correlation(repository: run.attributedRepository)
                        ))
                }
            }
        }
        return jobs
    }

    /// Up to `limit` runs to inspect, each run once. Half the slots are
    /// reserved for each status and either side may use the other's unused
    /// slots, so a backlog of unrelated queued runs cannot starve the
    /// in-progress runs (and their queued siblings), or the reverse. Within
    /// a status, the repositories share the slots (`sharedRuns`).
    static func selectRuns(queued: [RunRef], active: [RunRef], limit: Int) -> [RunRef] {
        let queuedIDs = Set(queued.map(\.id))
        let active = active.filter { !queuedIDs.contains($0.id) }
        let queuedTake = min(queued.count, max(limit / 2, limit - active.count))
        return sharedRuns(queued, limit: queuedTake) + sharedRuns(active, limit: limit - queuedTake)
    }

    /// Fetch jobs currently executing on this scope's runners. `runnerName`
    /// maps each job back to the VM that registered that runner — the basis
    /// for per-repo attribution of running work.
    public func runningJobs(matching labels: Set<String>) async throws -> [RunningJob] {
        let runs = try await activeRuns()
        let perRun = try await boundedMap(runs, limit: maxConcurrentReads) { run in
            try await self.fetchJobs(runID: run.id, repository: run.scopedRepository)
        }
        var jobs: [RunningJob] = []
        for (run, runJobs) in zip(runs, perRun) {
            for job in runJobs where job.status == "in_progress" {
                let jobLabels = Set(job.labels ?? [])
                if labels.isSubset(of: jobLabels) {
                    jobs.append(
                        RunningJob(
                            name: job.name, runnerName: job.runnerName,
                            repository: run.attributedRepository,
                            correlation: job.correlation(repository: run.attributedRepository),
                            labels: jobLabels.sorted()
                        ))
                }
            }
        }
        return jobs
    }
}

extension JSONDecoder {
    static var registrationDate: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
