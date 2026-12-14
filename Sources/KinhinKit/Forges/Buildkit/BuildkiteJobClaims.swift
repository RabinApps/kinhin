import Foundation

/// The jobs one Buildkite forge has reserved for its `strict` runners, so two runners never take the same one and a
/// reserved job still counts as waiting until its runner has it.
actor BuildkiteJobClaims {
    /// How long a reservation (and its token) lasts. A runner acquires its job seconds after it is reserved; one that
    /// never does frees the job after this long, since the Stacks API has no way to release it.
    static let reservationSeconds = 300
    /// Job states nothing more happens after.
    static let finishedStates: Set<String> = [
        "finished", "passed", "failed", "canceled", "timed_out", "skipped", "expired",
    ]

    private let client: BuildkiteStacksClient
    /// Names this account on this host; the queue is added per stack.
    private let keyPrefix: String
    private let pageTTL: TimeInterval
    private var registered: Set<String> = []
    /// Job id → when its reservation ends.
    private var claimed: [String: Date] = [:]
    /// Runner name → the job it was given, and the stack that holds it.
    private var runners: [String: (jobID: String, key: String)] = [:]
    private var finished: Set<String> = []
    private var statesReadAt: Date = .distantPast

    init(client: BuildkiteStacksClient, keyPrefix: String, pageTTL: TimeInterval = 3) {
        self.client = client
        self.keyPrefix = keyPrefix
        self.pageTTL = pageTTL
    }

    /// A stack key: letters, digits and `-` only, since it travels in a URL path, and at most 80 bytes. A longer one
    /// keeps its start and ends in a hash of the whole, so two queues never share a stack.
    static func stackKey(_ parts: [String]) -> String {
        let joined = parts.joined(separator: "-").lowercased()
        let key = String(joined.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        guard key.count > 80 else { return key }
        // FNV-1a: the same key in every process, unlike `Hasher`.
        let hash = key.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        return "\(key.prefix(71))-\(String(format: "%08x", hash))"
    }

    /// The ids of the jobs this forge holds.
    func held(now: Date = Date()) -> Set<String> {
        claimed = claimed.filter { $0.value > now }
        return Set(claimed.keys)
    }

    /// The first job of `queue` that `matches` and nothing here holds, reserved, with its one-job token.
    func acquire(runnerName: String, queue: String, matches: @Sendable ([String]) -> Bool) async throws
        -> JobAcquisition?
    {
        let key = Self.stackKey([keyPrefix, queue])
        if !registered.contains(key) {
            try await client.register(key: key, queue: queue)
            registered.insert(key)
        }
        let jobs: [BuildkiteStacksClient.ScheduledJob]
        do {
            jobs = try await scheduledJobs(key: key, queue: queue)
        } catch ForgeAPIError.notFound {
            registered.remove(key)  // Buildkite forgot the stack: register again next time.
            throw ForgeAPIError.notFound(forge: .buildkite, what: "the stack \(key)")
        }
        let candidates =
            jobs
            // The id reaches a guest script, so anything that is not a UUID is no job.
            .filter { UUID(uuidString: $0.id) != nil && matches($0.agentQueryRules ?? []) }
            .enumerated()
            .sorted { ($0.element.priority ?? 0, $1.offset) > ($1.element.priority ?? 0, $0.offset) }
            .map(\.element)
        for job in candidates {
            guard !held().contains(job.id) else { continue }
            // Claimed before the first suspension, so a runner asking meanwhile passes it over.
            claimed[job.id] = Date().addingTimeInterval(TimeInterval(Self.reservationSeconds))
            do {
                if try await client.reserve(key: key, jobID: job.id, seconds: Self.reservationSeconds),
                    let token = try await client.acquisitionToken(
                        key: key, jobID: job.id, seconds: Self.reservationSeconds)
                {
                    runners[runnerName] = (job.id, key)
                    return JobAcquisition(jobID: job.id, token: token)
                }
            } catch {
                claimed[job.id] = nil
                throw error
            }
            claimed[job.id] = nil
        }
        return nil
    }

    private func scheduledJobs(key: String, queue: String) async throws -> [BuildkiteStacksClient.ScheduledJob] {
        var jobs: [BuildkiteStacksClient.ScheduledJob] = []
        var cursor: String?
        for _ in 0..<10 {
            let page = try await client.scheduledJobs(key: key, queue: queue, after: cursor)
            if page.clusterQueue?.dispatchPaused == true { return [] }
            jobs += page.jobs
            guard let info = page.pageInfo, info.hasNextPage, let next = info.endCursor else { break }
            cursor = next
        }
        return jobs
    }

    /// Which of `names` were given a job that has ended. The answer is at most `pageTTL` old.
    func finishedRunners(_ names: [String]) async -> Set<String> {
        let open = { (held: (jobID: String, key: String)) in !self.finished.contains(held.jobID) }
        if names.contains(where: { runners[$0].map(open) ?? false }), Date().timeIntervalSince(statesReadAt) >= pageTTL
        {
            statesReadAt = Date()
            // Every open job at once, so one runner's asking never starves another's answer.
            for (key, jobs) in Dictionary(grouping: runners.values.filter(open), by: \.key) {
                do {
                    let states = try await client.jobStates(key: key, jobIDs: jobs.prefix(1000).map(\.jobID))
                    finished.formUnion(states.filter { Self.finishedStates.contains($0.value) }.keys)
                } catch {
                    Log.warn("buildkite", "reading job states failed: \(error.localizedDescription)")
                }
            }
        }
        return Set(names.filter { name in runners[name].map { finished.contains($0.jobID) } ?? false })
    }
}
