import Foundation

extension Daemon {
    /// Legacy/compat entry: a fixed engine, wrapped in a throwaway ref.
    /// (Production serves through engineRef so a reload can swap it.)
    static func handle(
        _ request: RPCRequest, engine: FleetEngine, configURL: URL = Paths.config, host: HostFacts = .current()
    ) async -> RPCResponse {
        await handle(request, engineRef: EngineRef(engine), configURL: configURL, host: host)
    }

    /// configURL is injectable so tests can exercise reload hermetically.
    /// The engine comes in through engineRef: a scope/shape edit forces a
    /// rebuild (fresh engine from the new file) rather than a live reload.
    /// The factory defaults to the production collaborators; tests inject
    /// one so a rebuild never touches the Keychain or tart.
    static func handle(
        _ request: RPCRequest,
        engineRef: EngineRef,
        configURL: URL = Paths.config,
        engineFactory: (@Sendable (KinhinConfig) throws -> FleetEngine)? = nil,
        benchmarks: BenchmarkRegistry = .shared,
        tasks: TaskScheduler? = nil,
        holdsGate: Bool = false,
        host: HostFacts = .current()
    ) async -> RPCResponse {
        // Everything that changes the fleet runs through the same FIFO gate
        // as a reload: a start/stop/pause/delete landing mid-rebuild would
        // otherwise act on the engine being detached while the replacement
        // never saw it. Reads (status, pipeline, logs, ping) stay concurrent.
        if !holdsGate, request.method.mutatesFleet {
            return await engineRef.serialized {
                await handle(
                    request, engineRef: engineRef, configURL: configURL, engineFactory: engineFactory,
                    benchmarks: benchmarks, tasks: tasks, holdsGate: true, host: host)
            }
        }
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        /// Decodes the request payload, logging why a malformed one was rejected.
        func decodePayload<T: Decodable>(_ type: T.Type) -> T? {
            guard let payload = request.payload else { return nil }
            do {
                return try decoder.decode(type, from: payload)
            } catch {
                Log.warn("daemon", "rejected malformed \(request.method) payload: \(error)")
                return nil
            }
        }
        do {
            // Resolve the engine per request (a rebuild swaps the box's
            // contents mid-flight; every method reads it fresh).
            guard let engine = engineRef.engine else {
                return try await answerWithoutEngine(request, tasks: tasks)
            }
            switch request.method {
            case .cancelTasks:
                await tasks?.cancelRuns()
                return RPCResponse(id: request.id, ok: true)
            case .ping:
                return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(PingReply()))
            case .status:
                // No payload (older clients) means the full status with usage.
                let includeUsage = decodePayload(StatusRequest.self)?.includeUsage ?? true
                var status = await engine.status(includeUsage: includeUsage)
                status.runningTasks = await tasks?.runningCount
                return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(status))
            case .start:
                await engine.start()
                return RPCResponse(id: request.id, ok: true)
            case .stop:
                await engine.stop()
                return RPCResponse(id: request.id, ok: true)
            case .pause:
                await engine.setPaused(true)
                return RPCResponse(id: request.id, ok: true)
            case .resume:
                // Also the way out of a drain whose waiter is gone; one still waiting takes it again.
                await engine.setDraining(false)
                await tasks?.setDraining(false)
                await engine.setPaused(false)
                return RPCResponse(id: request.id, ok: true)
            case .drain:
                await engine.setDraining(true, lease: DrainHold.lease)
                await tasks?.setDraining(true, lease: DrainHold.lease)
                return RPCResponse(id: request.id, ok: true)
            case .undrain:
                await engine.setDraining(false)
                await tasks?.setDraining(false)
                return RPCResponse(id: request.id, ok: true)
            case .deleteVM:
                guard let id = decodePayload(VMDeleteRequest.self)?.id else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"id\": \"...\"}")
                }
                try await engine.deleteVM(id: id)
                return RPCResponse(id: request.id, ok: true)
            case .pipelineDetail:
                guard let id = decodePayload(VMDeleteRequest.self)?.id else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"id\": \"...\"}")
                }
                // No job running is a valid answer: an ok response with no payload.
                let detail = try await engine.pipelineDetail(vmID: id)
                return RPCResponse(id: request.id, ok: true, payload: try detail.map { try encoder.encode($0) })
            case .requeueQueuedJobs:
                guard let ask = decodePayload(ForgeJobsRequest.self) else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"forge\": \"github\"}")
                }
                try await engine.requeueQueuedJobs(for: ask.forge)
                return RPCResponse(id: request.id, ok: true)
            case .skipQueuedJobs:
                guard let ask = decodePayload(ForgeJobsRequest.self) else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"forge\": \"github\"}")
                }
                try await engine.skipQueuedJobs(for: ask.forge)
                return RPCResponse(id: request.id, ok: true)
            case .pinQueuedJob, .unpinQueuedJob:
                guard let ask = decodePayload(QueuedJobRequest.self) else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"id\": \"...\"}")
                }
                if request.method == .pinQueuedJob {
                    try await engine.pinQueuedJob(id: ask.id, at: ask.index)
                } else {
                    try await engine.unpinQueuedJob(id: ask.id)
                }
                return RPCResponse(id: request.id, ok: true)
            case .pipelineLog:
                guard let ask = decodePayload(PipelineLogRequest.self) else {
                    return RPCResponse(
                        id: request.id, ok: false, error: "expected {\"id\": \"...\", \"jobID\": \"...\"}")
                }
                let log = try await engine.pipelineLog(vmID: ask.id, jobID: ask.jobID, stepIndex: ask.stepIndex)
                return RPCResponse(id: request.id, ok: true, payload: try log.map { try encoder.encode($0) })
            case .replaceGiteaToken, .replaceForgejoToken:
                // Gitea/Forgejo tokens are account tokens under the accounts
                // schema; the legacy RPC cases stay on the wire but route to
                // the account swap by forge name.
                let account = request.method == .replaceGiteaToken ? ForgeID.gitea.rawValue : ForgeID.forgejo.rawValue
                guard let replacement = decodePayload(GiteaTokenReplaceRequest.self) else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"token\": \"...\"}")
                }
                await engine.replaceToken(account: account, token: replacement.token)
                return RPCResponse(id: request.id, ok: true)
            case .replaceAccountToken:
                guard let replacement = decodePayload(AccountTokenReplaceRequest.self) else {
                    return RPCResponse(
                        id: request.id, ok: false, error: "expected {\"account\": \"...\", \"token\": \"...\"}")
                }
                await engine.replaceToken(account: replacement.account, token: replacement.token)
                return RPCResponse(id: request.id, ok: true)
            case .replaceToken:
                guard let replacement = decodePayload(TokenReplaceRequest.self) else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"pat\": \"...\"}")
                }
                // The caller (app or CLI) has already saved the token to the
                // Keychain; the daemon just swaps its in-memory client.
                await engine.replaceCredentials(pat: replacement.pat)
                return RPCResponse(id: request.id, ok: true)
            case .reloadConfig:
                // Runs under the gate (see above): two overlapping rebuilds
                // would each detach the same engine and launch a replacement,
                // leaving an orphan engine driving the fleet. The engine was
                // resolved after the gate was acquired, so it is current.
                return await reload(
                    request, engineRef: engineRef, configURL: configURL, engineFactory: engineFactory, host: host)
            case .benchStart:
                guard let options = decodePayload(BenchmarkOptions.self) else {
                    return RPCResponse(id: request.id, ok: false, error: "expected benchmark options")
                }
                // Starts detached and answers at once: a run outlives the RPC deadline. The run pauses and
                // resumes the fleet itself.
                let runID = try benchmarks.start(options: options, environment: engine.benchmarkEnvironment())
                return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(BenchStartReply(runID: runID)))
            case .benchStatus:
                let ask = decodePayload(BenchStatusRequest.self)
                guard let status = benchmarks.status(runID: ask?.runID) else {
                    throw BenchmarkError.unknownRun(ask?.runID ?? "(none started)")
                }
                let benchEncoder = JSONEncoder()
                benchEncoder.dateEncodingStrategy = .iso8601
                return RPCResponse(id: request.id, ok: true, payload: try benchEncoder.encode(status))
            case .benchCancel:
                let ask = decodePayload(BenchStatusRequest.self)
                guard benchmarks.cancel(runID: ask?.runID) else {
                    throw BenchmarkError.unknownRun(ask?.runID ?? "(none running)")
                }
                return RPCResponse(id: request.id, ok: true)
            case .healingStatus:
                return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(await engine.healingStatus()))
            case .healingApprove, .healingDismiss:
                guard let id = decodePayload(HealingEventRequest.self)?.id else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {\"id\": \"...\"}")
                }
                if request.method == .healingApprove {
                    try await engine.approveHealing(id: id)
                } else {
                    try await engine.dismissHealing(id: id)
                }
                return RPCResponse(id: request.id, ok: true)
            case .telemetryStatus:
                return RPCResponse(
                    id: request.id, ok: true, payload: try encoder.encode(await TelemetryService.shared.status()))
            case .etaStatus:
                let store = try await engine.etaStatus()
                return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(store))
            case .etaClear:
                guard decodePayload(ETAStoreRequest.self) != nil else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {}")
                }
                engine.etaClear()
                return RPCResponse(id: request.id, ok: true)
            case .etaRebuild:
                guard decodePayload(ETAStoreRequest.self) != nil else {
                    return RPCResponse(id: request.id, ok: false, error: "expected {}")
                }
                let reply = ETARebuildReply(enabled: engine.etaStore.enabled, rebuilt: await engine.etaRebuild())
                return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(reply))
            case .logs:
                let entries = Log.snapshot(limit: 300)
                return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(entries))
            }
        } catch {
            return RPCResponse(id: request.id, ok: false, error: error.localizedDescription)
        }
    }

    /// Apply an edited config.yaml: routing-only edits apply live to the
    /// running engine; anything else (scope, bounds, VM shape, images,
    /// accounts) rebuilds the engine from the new file. Failure (bad YAML,
    /// validation, or a config that would end running instances) leaves the
    /// running fleet untouched on its current config.
    /// Callers hold `engineRef`'s serial gate.
    static func reload(
        _ request: RPCRequest,
        engineRef: EngineRef,
        configURL: URL,
        engineFactory: (@Sendable (KinhinConfig) throws -> FleetEngine)?,
        host: HostFacts = .current()
    ) async -> RPCResponse {
        guard let engine = engineRef.engine else {
            return RPCResponse(
                id: request.id, ok: false, error: "no engine (rebuild failed) — fix the config and edit again")
        }
        do {
            let cfg = try ConfigLoader.load(from: configURL, host: host)
            let needsRebuild = FleetEngine.restartRequired(from: engine.activeConfig, to: cfg)
            // First, so a refused config changes neither telemetry nor engine (loading applied its storage locations).
            if needsRebuild { try engine.requireKeepsInstances(under: cfg) }
            // Telemetry settings apply in place (no engine rebuild): unchanged settings leave the exporters alone.
            await TelemetryService.shared.apply(cfg.telemetry)
            if needsRebuild {
                let replacement = try (engineFactory ?? Self.buildEngine)(cfg)
                switch await engine.handOver(to: replacement) {
                case .refused(let reason):
                    throw EngineError.reloadRefused(reason)
                case .rejected(let error):
                    // Startup verification failed (bad PAT, transient
                    // network): the old engine keeps serving instead of
                    // trading a running fleet for a dead one.
                    Log.error("daemon", "rebuild did not start: \(error) — keeping the previous engine")
                    return RPCResponse(id: request.id, ok: false, error: "restart failed: \(error)")
                case .handedOver(let wasRunning, let wasPaused):
                    engineRef.set(replacement)
                    Log.info(
                        "daemon",
                        "config change required a restart — engine rebuilt (running: \(wasRunning), paused: \(wasPaused))"
                    )
                    return RPCResponse(id: request.id, ok: true)
                }
            }
            engine.applyReloaded(config: cfg, host: ResourceProbe().snapshot())
            return RPCResponse(id: request.id, ok: true)
        } catch EngineError.reloadRefused(let reason) {
            Log.warn("daemon", "config not reloaded: \(reason)")
            return RPCResponse(id: request.id, ok: false, error: reason)
        } catch {
            return RPCResponse(id: request.id, ok: false, error: "reload failed: \(error.localizedDescription)")
        }
    }

    /// After a failed rebuild there is no engine, but tasks still run and a restart must still wait for them.
    private static func answerWithoutEngine(_ request: RPCRequest, tasks: TaskScheduler?) async throws -> RPCResponse {
        let why = "no engine (rebuild failed) — fix the config and edit again"
        switch request.method {
        case .cancelTasks:
            await tasks?.cancelRuns()
            if tasks != nil { return RPCResponse(id: request.id, ok: true) }
        case .drain:
            await tasks?.setDraining(true, lease: DrainHold.lease)
            if tasks != nil { return RPCResponse(id: request.id, ok: true) }
        case .undrain, .resume:
            await tasks?.setDraining(false)
            if tasks != nil { return RPCResponse(id: request.id, ok: true) }
        case .status:
            // Only while a task runs: otherwise the error says more than an empty fleet would.
            if let running = await tasks?.runningCount, running > 0 {
                var status = FleetStatus(running: false)
                // A startup alert keeps a restart from handing this over as a fleet the user stopped.
                status.setAlert("startup", why)
                status.runningTasks = running
                return RPCResponse(id: request.id, ok: true, payload: try JSONEncoder().encode(status))
            }
        default: break
        }
        return RPCResponse(id: request.id, ok: false, error: why)
    }
}
