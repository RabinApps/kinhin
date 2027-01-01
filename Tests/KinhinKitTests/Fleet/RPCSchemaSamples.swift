import Foundation

@testable import KinhinKit

/// One fully filled instance of every type that crosses the RPC, for `RPCSchemaExport` to reflect over and for
/// the schema tests to encode. "Filled" means every optional set and every array and dictionary holding an
/// entry; the exporter reports a sample that is not.
enum RPCSchemaSamples {
    /// What a method takes and answers.
    struct Contract {
        var request: Any?
        /// The method also works with no payload at all.
        var requestOptional = false
        var response: Any?
        /// The definition's name when the response is not one struct (`logs` answers an array).
        var responseName: String?
        /// The method answers `ok` with no payload when there is nothing to show.
        var responseOptional = false
        var dates = RPCSchemaExport.Dates.reference
    }

    /// Exhaustive on purpose: a new `RPCMethod` does not compile until it has a contract here.
    static func contract(for method: RPCMethod) -> Contract {
        switch method {
        case .ping: return Contract(response: pingReply)
        case .status: return Contract(request: statusRequest, requestOptional: true, response: fleetStatus)
        case .start, .stop, .pause, .resume, .drain, .undrain, .cancelTasks, .reloadConfig:
            return Contract()
        case .deleteVM: return Contract(request: vmDeleteRequest)
        case .pipelineDetail:
            return Contract(request: vmDeleteRequest, response: pipelineDetail, responseOptional: true)
        case .pipelineLog:
            return Contract(request: pipelineLogRequest, response: pipelineLog, responseOptional: true)
        case .requeueQueuedJobs, .skipQueuedJobs: return Contract(request: forgeJobsRequest)
        case .pinQueuedJob, .unpinQueuedJob: return Contract(request: queuedJobRequest)
        case .replaceToken: return Contract(request: tokenReplaceRequest)
        case .replaceGiteaToken: return Contract(request: giteaTokenReplaceRequest)
        case .replaceForgejoToken: return Contract(request: forgejoTokenReplaceRequest)
        case .replaceAccountToken: return Contract(request: accountTokenReplaceRequest)
        case .logs: return Contract(response: [logEntry], responseName: "LogEntries")
        case .benchStart: return Contract(request: benchmarkOptions, response: benchStartReply)
        case .benchStatus:
            return Contract(
                request: benchStatusRequest, requestOptional: true, response: benchmarkRunStatus, dates: .iso8601)
        case .benchCancel: return Contract(request: benchStatusRequest, requestOptional: true)
        case .healingStatus: return Contract(response: healingSnapshot)
        case .healingApprove, .healingDismiss: return Contract(request: healingEventRequest)
        case .telemetryStatus: return Contract(response: telemetryStatus)
        case .etaStatus: return Contract(response: etaStatus)
        case .etaClear: return Contract(request: ETAStoreRequest())
        case .etaRebuild:
            return Contract(request: ETAStoreRequest(), response: ETARebuildReply(enabled: true, rebuilt: true))
        }
    }

    // MARK: - Envelope

    static let request = RPCRequest(id: 1, method: .status, payload: Data("{}".utf8))
    static let response = RPCResponse(id: 1, ok: true, payload: Data("{}".utf8), error: "why")

    // MARK: - Requests

    nonisolated(unsafe) static let statusRequest = Daemon.StatusRequest(includeUsage: false)
    nonisolated(unsafe) static let vmDeleteRequest = Daemon.VMDeleteRequest(id: "kinhin-1717000000-a1b2c3d4")
    nonisolated(unsafe) static let pipelineLogRequest = Daemon.PipelineLogRequest(
        id: "kinhin-1", jobID: "job-1", stepIndex: 2)
    static let queuedJobRequest = Daemon.QueuedJobRequest(id: "github:42", index: 0)
    static let forgeJobsRequest = Daemon.ForgeJobsRequest(forge: .github)
    static let healingEventRequest = Daemon.HealingEventRequest(id: "h-0123abcd")
    static let benchStatusRequest = Daemon.BenchStatusRequest(runID: "bench-1")
    static let tokenReplaceRequest = TokenReplaceRequest(pat: "ghp_example")
    static let giteaTokenReplaceRequest = GiteaTokenReplaceRequest(token: "example")
    static let forgejoTokenReplaceRequest = ForgejoTokenReplaceRequest(token: "example")
    static let accountTokenReplaceRequest = AccountTokenReplaceRequest(account: "work", token: "example")
    static let benchmarkOptions = BenchmarkOptions(
        suites: [.boot, .toolchains], intensity: .thorough, iterations: 3, runtimes: [.tart, .docker],
        toolchains: ["go"], allToolchains: true, includeHost: true, networkURL: "https://example.com/r.git",
        projectPath: "/tmp/project", keep: true, force: true, confirmed: true)

    // MARK: - Responses

    static let pingReply = PingReply()
    static let benchStartReply = Daemon.BenchStartReply(runID: "bench-1")

    /// A time with a fraction, so the sample proves dates are fractional numbers.
    static let when = Date(timeIntervalSinceReferenceDate: 800_000_000.5)

    static let vmRecord: VMRecord = {
        var record = VMRecord(id: "kinhin-1717000000-a1b2c3d4", phase: .busy, createdAt: when)
        record.updatedAt = when
        record.runnerName = "kinhin-1717000000-a1b2c3d4"
        record.ip = "192.168.64.5"
        record.platform = "gitea"
        record.runtime = "tart"
        record.job = "build"
        record.pooled = true
        record.awaitingJob = true
        record.retiring = true
        record.image = "kinhin-go"
        record.pool = "linux"
        record.cpus = 4
        record.memoryGB = 8
        record.requested = JobResources(cpus: 4, memoryGB: 8)
        record.isolation = "strict"
        record.outsideRunner = true
        record.runners = 2
        record.softnet = true
        record.sandbox = true
        record.runnerSudo = false
        record.repos = ["acme/api"]
        record.runningJobs = [
            RunningJobStamp(
                runner: "kinhin-1-r1", job: "build", repo: "acme/api", enqueuedAt: when, startedAt: when)
        ]
        record.unattributedReason = "runner kinhin-1-r2 reports busy"
        record.usage = ResourceUsage(cpuPercent: 12.5, memoryUsedMB: 2048, memoryLimitMB: 8192, diskUsedGB: 30)
        record.error = "boom"
        return record
    }()

    static let healingEvent = HealingEvent(
        id: "h-0123abcd",
        signal: HealingSignal(
            kind: .credentials, subject: "work", detail: "token rejected", evidence: .authRejected,
            setupAction: "replace-token"),
        remediation: Remediation(.replaceToken, subject: "work"), source: .advisor, outcome: .pending,
        detail: "waiting", explanation: "the token expired", at: when)

    static let healingSnapshot = HealingSnapshot(
        enabled: true, automatic: true, advisor: "on-device", events: [healingEvent])

    static let queuedJob: FleetJobsReport.Entry = {
        var entry = FleetJobsReport.Entry(
            name: "build", repo: "acme/api", forge: "work", vm: "kinhin-1", runner: "kinhin-1", enqueuedAt: when,
            startedAt: when, position: 1, id: "github:42", pool: "tart", pinned: true, image: "tahoe-base",
            unservable: "no image has the label")
        entry.resources = JobResources(cpus: 8, memoryGB: 16)
        return entry
    }()

    static let fleetStatus: FleetStatus = {
        var status = FleetStatus(
            running: true, paused: true, autoResume: true, pollInterval: 30, queuePolledAt: when, queueDepth: 3,
            desired: 2, capacityCap: 4, jobCapacity: 8, queueByRepo: ["acme/api": 3],
            runningByRepo: ["acme/api": 1], records: [vmRecord], lastError: "boom", updatedAt: when,
            runtime: "tart", capacityByRuntime: ["tart": "2"], diskPressureNotice: "disk is low",
            forges: [AttachedForge(account: "work", forge: .github, attributesByRepo: true)])
        status.draining = true
        status.runningTasks = 1
        status.currentPollInterval = 60
        status.pollSlowdown = "idle"
        status.rateLimitResetAt = when
        status.queueByForge = ["work": 3]
        status.queuedJobs = [queuedJob]
        status.alerts = [FleetStatusAlert(source: "reconcile", message: "boom")]
        status.imageNotice = "baking image"
        status.host = HostUsage(cpuPercent: 10.5, memoryUsedGB: 8.5, memoryTotalGB: 16.5)
        status.healing = healingSnapshot
        return status
    }()

    static let pipelineDetail = PipelineDetail(
        forge: .gitlab, title: "CI", repository: "acme/api", ref: "main", sha: "abc123",
        url: "https://example.com/1",
        state: .running, startedAt: when,
        jobs: [
            PipelineJob(
                id: "1", name: "build", state: .succeeded, startedAt: when, finishedAt: when,
                url: "https://example.com/1/1",
                steps: [
                    PipelineStep(
                        name: "compile", state: .failed, startedAt: when, finishedAt: when, logRef: "step-1",
                        estimatedDurationSeconds: 90.5)
                ], isCurrent: true, logRef: "job-1", runnerName: "kinhin-1", estimatedDurationSeconds: 300.5)
        ], granularity: .step, fetchedAt: when)

    static let pipelineLog = PipelineLog(text: "output", scope: .step, truncated: true, fetchedAt: when)

    static let telemetryStatus = TelemetryStatus(
        enabled: true, signals: ["metrics"], otlpProtocol: "http/protobuf",
        endpoints: ["metrics": "https://collector.example.com/v1/metrics"], prometheus: "127.0.0.1:9464",
        jobAttributes: ["repo"], startedAt: when, exportFailures: 2, lastFailureAt: when, lastFailure: "refused",
        samplingRatio: 0.25, persist: true)

    static let etaStatus = ETAStatus(
        enabled: true, storeBuilt: true,
        queueClear: QueueClearETA(
            samples: 40, typicalDurationSeconds: 300.5, medianDurationSeconds: 280.5, queueDepth: 3,
            effectiveJobCapacity: 2, estimatedClearSeconds: 450.5, confidence: .medium,
            jobEstimates: [QueueJobETA(id: "github:42", estimatedFinishSeconds: 120.5)]),
        samples: 40, minSamples: 20, lookbackDays: 30,
        runningJobEstimates: [RunningJobETA(vm: "kinhin-1", runner: "kinhin-1-r1", estimatedRemainingSeconds: 60.5)])

    static let benchmarkReport = BenchmarkReport(
        runID: "bench-1", startedAt: whenWholeSeconds, finishedAt: whenWholeSeconds, kinhinVersion: "1.0.0",
        host: BenchmarkReport.Host(
            chip: "Apple M4", cores: 10, memoryGB: 32, freeDiskGB: 400, arm64: true, os: "26.0"),
        setup: BenchmarkReport.Setup(
            image: "tahoe-base", containerImage: "alpine", dockerImage: "ubuntu", runtimes: ["tart"], vmCPU: 4,
            vmMemoryGB: 8, softnet: true), intensity: "quick",
        suites: [
            BenchmarkSuiteResult(
                name: "boot", runtime: "tart", platform: "macos", status: .failed, skipReason: "none",
                error: "boom",
                notes: ["unisolated"],
                steps: [
                    BenchmarkStep(
                        name: "boot", durationMs: 1234.5, minMs: 1000.5, maxMs: 1500.5, samples: 3,
                        throughput: 1.5, note: "n", skipped: false)
                ],
                toolchains: [
                    ToolchainBenchRow(
                        tool: "go", platform: "linux", runtime: "docker", installer: "brew", status: .ran,
                        installMs: 1.5, verifyMs: 2.5, workloadMs: 3.5, workload: "build", skipReason: "s",
                        note: "n")
                ])
        ])

    /// ISO 8601 carries whole seconds.
    static let whenWholeSeconds = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static let benchmarkRunStatus = BenchmarkRunStatus(
        runID: "bench-1", state: .finished,
        progress: BenchmarkProgress(
            phase: "running", suite: "boot", runtime: "tart", step: "exec-ready",
            completed: benchmarkReport.suites),
        startedAt: whenWholeSeconds, elapsedSeconds: 12.5, report: benchmarkReport, error: "boom")

    static let logEntry = Log.Entry(timestamp: when, level: "info", component: "daemon", message: "up", seq: 7)

    // MARK: - The samples the tests encode

    /// Every sample, with its definition's name and the date encoding its payload travels in.
    static var all: [(name: String, sample: any Encodable, dates: RPCSchemaExport.Dates)] {
        var found: [(name: String, sample: any Encodable, dates: RPCSchemaExport.Dates)] = []
        func add(_ sample: Any?, name: String? = nil, _ dates: RPCSchemaExport.Dates = .reference) {
            guard let sample = sample as? any Encodable else { return }
            found.append((name ?? RPCSchemaExport.typeName(type(of: sample)), sample, dates))
        }
        add(request)
        add(response)
        for method in RPCMethod.allCases {
            let contract = contract(for: method)
            add(contract.request)
            add(contract.response, name: contract.responseName, contract.dates)
        }
        return found
    }
}
