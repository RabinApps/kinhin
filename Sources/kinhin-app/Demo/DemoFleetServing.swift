#if DEBUG
    import Foundation
    import KinhinKit
    import Synchronization

    /// A `FleetServing` that replays a `DemoTimeline` instead of running anything:
    /// no engine, daemon, forge, VM or Keychain. Debug builds only, switched on
    /// with `KINHIN_DEMO=<built-in name or .json path>` (see `AppDelegate.bootstrapEngine`).
    final class DemoFleetServing: FleetServing {
        private struct State {
            var running = true
            var paused = false
            var origin: Date
        }

        private let timeline: DemoTimeline
        private let clock: @Sendable () -> Date
        private let state: Mutex<State>

        init(
            timeline: DemoTimeline = .launch, origin: Date? = nil, clock: @escaping @Sendable () -> Date = { Date() }
        ) {
            self.timeline = timeline
            self.clock = clock
            state = Mutex(State(origin: origin ?? clock()))
        }

        var logName: String { "demo" }

        /// The forges the script queues work on, in first-use order.
        var forgeNames: [String] {
            var seen: [String] = []
            for job in timeline.jobs where !seen.contains(job.account) { seen.append(job.account) }
            return seen
        }

        /// The demo named by `KINHIN_DEMO`: a built-in script name (`launch`) or a path to a `.json` script.
        /// `KINHIN_DEMO_ORIGIN` (seconds since 1970) fixes when the script starts, so a recording can line the
        /// script up with a voice-over; before it the fleet is idle. Nil when the variable is unset or the script
        /// is unusable (the reason is logged).
        static func fromEnvironment(
            _ environment: [String: String] = ProcessInfo.processInfo.environment
        ) -> DemoFleetServing? {
            guard let name = environment["KINHIN_DEMO"], !name.isEmpty else { return nil }
            do {
                let origin = environment["KINHIN_DEMO_ORIGIN"].flatMap(Double.init).map(
                    Date.init(timeIntervalSince1970:))
                return DemoFleetServing(timeline: try DemoTimeline.load(name), origin: origin)
            } catch {
                Log.error("app", "KINHIN_DEMO=\(name): \(error)")
                return nil
            }
        }

        private func snapshot() -> (elapsed: Double, now: Date, running: Bool, paused: Bool) {
            let now = clock()
            return state.withLock { ($0.origin.distance(to: now), now, $0.running, $0.paused) }
        }

        func status() async throws -> FleetStatus {
            let s = snapshot()
            return timeline.status(elapsed: s.elapsed, now: s.now, running: s.running, paused: s.paused)
        }

        func start() async throws {
            state.withLock {
                $0.running = true
                $0.origin = clock()
            }
        }

        func stop() async throws { state.withLock { $0.running = false } }

        func setPaused(_ paused: Bool) async throws { state.withLock { $0.paused = paused } }

        func deleteVM(id: String) async throws {}

        func pipelineDetail(vmID: String) async throws -> PipelineDetail? {
            let s = snapshot()
            return timeline.pipeline(vmID: vmID, elapsed: s.elapsed, now: s.now)
        }

        func pipelineLog(vmID: String, jobID: String, stepIndex: Int?) async throws -> PipelineLog? {
            PipelineLog(
                text: DemoTimeline.log(forStep: stepIndex), scope: stepIndex == nil ? .job : .step, fetchedAt: clock())
        }

        /// A scripted ETA store: empty, then building samples, then a ready estimate as the loop plays.
        func etaStatus() async throws -> ETAStatus {
            let elapsed = snapshot().elapsed
            let minSamples = 20
            let lookbackDays = 30
            if elapsed < 6 {
                return ETAStatus(
                    enabled: true, storeBuilt: false, queueClear: nil, samples: 0, minSamples: minSamples,
                    lookbackDays: lookbackDays)
            }
            if elapsed < 16 {
                return ETAStatus(
                    enabled: true, storeBuilt: true, queueClear: nil, samples: 12, minSamples: minSamples,
                    lookbackDays: lookbackDays)
            }
            let queueDepth = 5
            let capacity = 8
            let mean = 78.0
            let median = 72.0
            let queuedIDs = ["github#3", "github#4", "github#0", "github#1", "github#2"]
            let jobEstimates = queuedIDs.map { QueueJobETA(id: $0, estimatedFinishSeconds: mean) }
            return ETAStatus(
                enabled: true, storeBuilt: true,
                queueClear: QueueClearETA(
                    samples: 24, typicalDurationSeconds: mean, medianDurationSeconds: median, queueDepth: queueDepth,
                    effectiveJobCapacity: capacity,
                    estimatedClearSeconds: Double(queueDepth) * mean / Double(capacity), confidence: .high,
                    jobEstimates: jobEstimates),
                samples: 24, minSamples: minSamples, lookbackDays: lookbackDays,
                runningJobEstimates: [
                    RunningJobETA(vm: "kinhin-vm-a1", runner: "kinhin-vm-a1", estimatedRemainingSeconds: 49)
                ])
        }

        func etaClear() async throws {}
        func etaRebuild() async throws {}

        func rotate(_ target: CredentialRotation.Target, token: String) async throws {}
        func requeueQueuedJobs(for forge: ForgeID) async throws {}
        func skipQueuedJobs(for forge: ForgeID) async throws {}
        func pinQueuedJob(id: String, at index: Int?) async throws {}
        func unpinQueuedJob(id: String) async throws {}
    }
#endif
