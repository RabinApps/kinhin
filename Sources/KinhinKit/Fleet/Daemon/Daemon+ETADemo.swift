#if DEBUG
    import Foundation
    import Synchronization

    // MARK: - Debug-only ETA demo daemon (scripts/eta-replay.sh)

    extension Daemon {
        /// Serves the debug-only scripted ETA daemon when `KINHIN_ETA_DEMO=1` is set.
        /// Returns false when the variable is unset, so `Daemon.run()` serves the real fleet.
        static func runETADemoIfRequested() async throws -> Bool {
            guard ProcessInfo.processInfo.environment["KINHIN_ETA_DEMO"] == "1" else { return false }
            let fixture = try ETADemoFixture.fromEnvironment()
            try await fixture.run()
            return true
        }
    }

    /// A minimal stand-in daemon for recording `kinhin eta status` without a
    /// forge, token, VM or network: it writes synthetic finished-job timings into
    /// the real `TimingStore` over time and answers the ETA RPC methods.
    private final class ETADemoFixture: Sendable {
        private struct Settings: Sendable {
            let minSamples: Int
            let finalJobs: Int
            let jobInterval: Duration
            let startDelay: Duration
            /// When set, the replay waits for the file `record` in this folder before the first job and for `finish`
            /// before the second, so a recording can capture each state however slow the machine is.
            let gate: URL?
            let queueDepth: Int
            let capacity: Int
        }

        private struct State: Sendable {
            var records: [TimingRecord] = []
            var nextIndex = 0
        }

        /// One realistic duration per finished job, cycled for determinism.
        private static let durations: [Double] = [62, 74, 58, 105, 68, 81, 54, 92]
        private static let runtimes = ["tart", "appleContainer", "docker"]
        private static let forges = ["github", "gitea", "gitlab"]

        private let store: TimingStore
        private let settings: Settings
        private let state = Mutex(State())

        private init(store: TimingStore, settings: Settings) {
            self.store = store
            self.settings = settings
        }

        static func fromEnvironment() throws -> ETADemoFixture {
            let eta: KinhinConfig.EtaConfig
            if FileManager.default.fileExists(atPath: Paths.config.path) {
                let yaml = try String(contentsOf: Paths.config, encoding: .utf8)
                eta = try ConfigLoader.parse(yaml).eta
            } else {
                eta = .default
            }
            let env = ProcessInfo.processInfo.environment
            let jobMS = clampedInt(env["KINHIN_ETA_DEMO_JOB_MS"], defaultValue: 150, in: 10...10_000)
            let delayMS = clampedInt(env["KINHIN_ETA_DEMO_START_DELAY_MS"], defaultValue: 2000, in: 0...60_000)
            let queueDepth = clampedInt(env["KINHIN_ETA_DEMO_QUEUE_DEPTH"], defaultValue: 5, in: 0...10_000)
            let capacity = clampedInt(env["KINHIN_ETA_DEMO_CAPACITY"], defaultValue: 8, in: 1...10_000)
            let settings = Settings(
                minSamples: eta.minSamples,
                finalJobs: min(eta.maxSamples, max(1, eta.minSamples)),
                jobInterval: .milliseconds(jobMS),
                startDelay: .milliseconds(delayMS),
                gate: env["KINHIN_ETA_DEMO_GATE"].map { URL(fileURLWithPath: $0, isDirectory: true) },
                queueDepth: queueDepth,
                capacity: capacity)
            let store = TimingStore(
                storeURL: Paths.appSupport.appendingPathComponent("eta.sqlite"),
                config: eta)
            return ETADemoFixture(store: store, settings: settings)
        }

        private static func clampedInt(_ raw: String?, defaultValue: Int, in range: ClosedRange<Int>) -> Int {
            guard let raw, let value = Int(raw), range.contains(value) else { return defaultValue }
            return value
        }

        func run() async throws {
            Paths.ensureSupportDirectories()
            try DaemonLock.holdForProcess()
            let socketURL = RPCPaths.socket
            Log.info("eta-demo", "serving scripted ETA replay on \(socketURL.path)")
            let writer = Task { [self] in
                do {
                    try await Task.sleep(for: settings.startDelay)
                    try await waitForGate("record")
                    guard finishNextJob() else { return }
                    try await waitForGate("finish")
                    while finishNextJob() {
                        try await Task.sleep(for: settings.jobInterval)
                    }
                } catch is CancellationError {
                    return
                } catch {
                    Log.warn("eta-demo", "finished-job replay stopped: \(error.localizedDescription)")
                }
            }
            defer { writer.cancel() }
            let signals = installTerminationHandlers(socketURL: socketURL)
            defer { for source in signals { source.cancel() } }
            try await RPCServer.serve(socketURL: socketURL) { [self] request in
                await handle(request)
            }
        }

        private func waitForGate(_ name: String) async throws {
            guard let file = settings.gate?.appendingPathComponent(name) else { return }
            while !FileManager.default.fileExists(atPath: file.path) {
                try await Task.sleep(for: .milliseconds(20))
            }
        }

        /// Records one synthetic finished job. False once the scripted batch is done.
        private func finishNextJob() -> Bool {
            state.withLock { current in
                guard current.nextIndex < settings.finalJobs else { return false }
                let index = current.nextIndex
                let duration = Self.durations[index % Self.durations.count]
                let record = TimingRecord(
                    capturedAt: Date(),
                    job: TimingJob(
                        id: "job-\(index + 1)",
                        runID: "run-\((index / 4) + 1)",
                        forge: Self.forges[index % Self.forges.count],
                        runtime: Self.runtimes[index % Self.runtimes.count]),
                    durationSeconds: duration,
                    queueWaitSeconds: 4,
                    outcome: .success)
                store.write(record)
                current.records.append(record)
                current.nextIndex += 1
                return true
            }
        }

        private func etaStatus() -> ETAStatus {
            let samples = store.sampleCount()
            let built = store.isBuilt
            let estimate: QueueClearETA?
            if samples >= settings.minSamples {
                let all = store.samples()
                let typical = store.typicalDuration()
                let mean = typical?.mean
                let median = typical?.median
                let clear: Double?
                if settings.queueDepth > 0, let mean, mean > 0, settings.capacity > 0 {
                    clear = Double(settings.queueDepth) / (Double(settings.capacity) / mean)
                } else {
                    clear = nil
                }
                let unknown = all.filter { RuntimeID(rawValue: $0.runtime) == nil }.count
                let confidence = ETAConfidence.compute(
                    durations: all.map(\.durationSeconds),
                    latestSampleAt: all.map(\.capturedAt).max(),
                    lookbackDays: store.config.lookbackDays,
                    unknownRuntimeSamples: unknown,
                    fallbackRuntimes: [])
                estimate = QueueClearETA(
                    samples: samples,
                    typicalDurationSeconds: mean,
                    medianDurationSeconds: median,
                    queueDepth: settings.queueDepth,
                    effectiveJobCapacity: settings.capacity,
                    estimatedClearSeconds: clear,
                    confidence: confidence)
            } else {
                estimate = nil
            }
            return ETAStatus(
                enabled: store.enabled, storeBuilt: built, queueClear: estimate, samples: samples,
                minSamples: store.config.minSamples, lookbackDays: store.config.lookbackDays)
        }

        private func clear() {
            state.withLock { current in
                store.clear()
                current.records.removeAll()
                current.nextIndex = 0
            }
        }

        private func rebuild() -> Bool {
            let captured = state.withLock { $0.records }
            let records = captured.isEmpty ? store.allRecords() : captured
            guard !records.isEmpty else { return false }
            store.rebuild(from: records)
            return true
        }

        private func handle(_ request: RPCRequest) async -> RPCResponse {
            let encoder = JSONEncoder()
            do {
                switch request.method {
                case .ping:
                    return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(PingReply()))
                case .etaStatus:
                    return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(etaStatus()))
                case .etaClear:
                    guard decodedStoreRequest(request) else {
                        return RPCResponse(id: request.id, ok: false, error: "expected {}")
                    }
                    clear()
                    return RPCResponse(id: request.id, ok: true)
                case .etaRebuild:
                    guard decodedStoreRequest(request) else {
                        return RPCResponse(id: request.id, ok: false, error: "expected {}")
                    }
                    let reply = ETARebuildReply(enabled: store.enabled, rebuilt: rebuild())
                    return RPCResponse(id: request.id, ok: true, payload: try encoder.encode(reply))
                default:
                    return RPCResponse(
                        id: request.id, ok: false,
                        error: "ETA demo daemon serves only ping and eta status/clear/rebuild")
                }
            } catch {
                return RPCResponse(id: request.id, ok: false, error: error.localizedDescription)
            }
        }

        private func decodedStoreRequest(_ request: RPCRequest) -> Bool {
            guard let payload = request.payload else { return false }
            do {
                _ = try JSONDecoder().decode(ETAStoreRequest.self, from: payload)
                return true
            } catch {
                return false
            }
        }

        private func installTerminationHandlers(socketURL: URL) -> [any DispatchSourceSignal] {
            [SIGTERM, SIGINT].map { number in
                signal(number, SIG_IGN)
                let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
                let path = socketURL.path
                source.setEventHandler {
                    _ = unlink(path)
                    exit(0)
                }
                source.resume()
                return source
            }
        }
    }
#endif
