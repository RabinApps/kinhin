import Foundation
import Synchronization

// FleetEngine — live config reload: what a running engine can adopt in
// place (routing, caps, labels, projects) and the hand-off when it must be rebuilt.
extension FleetEngine {
    /// Which parts of a config edit the *running* engine can adopt without
    /// a rebuild: the routing model (pools/routes/budget), the capacity
    /// partition, the forges' label sets (`Forge.relabeled`), the named `images:` entries,
    /// the `projects:` rules and every `min_idle` floor (`image_min_idle`, `images[].min_idle`,
    /// `container.min_idle`, each pool's `min_idle`, `docker.min_idle`) — exactly what
    /// `applyReloaded` swaps under the locks. Everything else (bounds, poll cadence, per-VM shape,
    /// reserve, forge sections, toolchains) lives in the frozen `config` the
    /// engine was built with, so a change there silently does nothing until
    /// the engine is rebuilt.
    public static func restartRequired(from old: KinhinConfig, to new: KinhinConfig) -> Bool {
        // The Tart switch lives in `runtimes:` but feeds the frozen config's warm and `min_idle` floors.
        if old.tartEnabled != new.tartEnabled { return true }
        // Route and project `isolation:` is read from the frozen config, so an edit to it needs a rebuild.
        if isolationOverrides(old) != isolationOverrides(new) { return true }
        // The host runtime is built with its sandbox mode, which a route moving to `host` can change by inheritance
        // without editing any `isolation:`.
        if old.hostSandboxMode != new.hostSandboxMode { return true }
        var a = old
        var b = new
        a.runtimes = nil
        b.runtimes = nil
        a.projects = []
        b.projects = []
        a.images = []
        b.images = []
        a.labels = []
        b.labels = []
        // The `min_idle` floors travel in the router snapshot, so editing one never rebuilds the engine. Pool
        // existence, `max` and every other field still compare.
        a.imageMinIdle = 0
        b.imageMinIdle = 0
        a.container = a.container?.withoutMinIdle()
        b.container = b.container?.withoutMinIdle()
        a.docker?.minIdle = 0
        b.docker?.minIdle = 0
        // Telemetry is owned by the process's `TelemetryService`, which applies it in place.
        a.telemetry = .default
        b.telemetry = .default
        return a != b
    }

    private static func isolationOverrides(_ config: KinhinConfig) -> [String] {
        let routes = (config.runtimes?.routes ?? []).compactMap { route in
            route.isolation.map { "route \(route.pattern) \($0.rawValue)" }
        }
        let projects = config.projects.compactMap { project in
            project.isolation.map { "project \(project.pattern) \($0.rawValue)" }
        }
        return (routes + projects).sorted()
    }

    /// The frozen config this engine instance was built with — read live
    /// (e.g. to diff against the on-disk file before deciding between a
    /// hot reload and a rebuild).
    public var activeConfig: KinhinConfig { config }

    /// Stop scaling and cancel lifecycle work while keeping every spawned
    /// instance and its record: the replacement engine's recovery adopts
    /// them (rebooted engine: phases move back to booting where needed).
    /// Deliberately NOT `stop()` — that tears all instances down, which a
    /// config rebuild must never do.
    public func detachKeepingInstances() async {
        runState.withLock { $0.running = false }
        // An attempt to start may be under way; it launches nothing once `running` is false.
        await drain([cancelStartRetry()].compactMap { $0 }, timeout: lifecycleDrainTimeout)
        healing.stopLoop()
        stopAlerting()
        cachePruneTask?.cancel()
        cachePruneTask = nil
        stopImageUpdateChecks()
        // Wait out an in-flight reconcile pass first: one already in its
        // spawn loop could otherwise start a lifecycle after the drain below
        // and keep driving an instance the replacement engine adopts.
        let reconcile = reconcileTask
        reconcileTask = nil
        if let reconcile {
            reconcile.cancel()
            await drain([reconcile], timeout: lifecycleDrainTimeout)
        }
        // The replacement asks for its own places in line.
        instanceLedger?.withdrawFleetTickets()
        let tasks = lifecycleTasks.withLock { tasks -> [Task<Void, Never>] in
            defer { tasks.removeAll() }
            return Array(tasks.values)
        }
        for task in tasks { task.cancel() }
        await drain(tasks, timeout: lifecycleDrainTimeout)
        // The live-output streams outlive their lifecycle task (a classic runner's runs as long as its instance);
        // the replacement engine starts its own for the instances it adopts.
        guestLogs.cancelAllTails()
        // Background work the pass started: a forge attach is cancelled, but a teardown is let finish
        // (cancelling one mid-way would drop its record) so the replacement never races it.
        let retry = forgeState.withLock { state in
            defer { state.retry.inFlight = nil }
            return state.retry.inFlight
        }
        // Cancel the in-flight forge attach, if any.
        retry?.cancel()
        await drain([retry].compactMap { $0 }, timeout: lifecycleDrainTimeout)
        await settleDeletes(timeout: lifecycleDrainTimeout)
        // The listeners' poll tasks retain themselves, so a detached engine that left them running would leave
        // orphans retrying against a freed engine forever ("the engine was replaced"), still holding sessions.
        await stopAttachedListeners()
        invalidateRegistrationTokens()
    }

    /// What `handOver(to:)` did.
    public enum HandOverResult: Sendable, Equatable {
        /// The replacement now owns the fleet; the old engine is detached.
        case handedOver(wasRunning: Bool, wasPaused: Bool)
        /// The replacement could not start (bad PAT, transient network). The
        /// old engine is untouched and still owns the fleet.
        case rejected(String)
        /// The new config would end running instances. The old engine still owns the fleet.
        case refused(String)
    }

    /// Replace this engine with `replacement` (built from a new config)
    /// without stopping any instance. The one ordering both the daemon and
    /// the app rebuild must follow, so no instance is ever driven by two
    /// engines at once:
    ///   1. verify the replacement's forges while this engine still owns the
    ///      fleet (nothing is adopted yet; a failure leaves this one serving),
    ///   2. detach and drain this engine,
    ///   3. only then let the replacement recover and start reconciling.
    /// A new config that would end an instance is refused, before this engine is detached whenever that shows by then.
    /// A stopped fleet stays stopped, a paused one stays paused, and one still trying to start goes on trying.
    /// Callers must serialize hand-overs (the daemon's `EngineRef` gate).
    public func handOver(to replacement: FleetEngine) async -> HandOverResult {
        if let reason = reloadRefusal(for: replacement.config) { return .refused(reason) }
        let previous = await status()
        let wasRunning = previous.running
        let wasPaused = previous.paused
        let (drainHold, stopped) = runState.withLock { ($0.drainHold, $0.stopped) }
        if wasRunning {
            replacement.markRunning()
            guard await replacement.prepareStart() else {
                let error = await replacement.status().lastError ?? "startup verification failed"
                return .rejected(error)
            }
            // This engine kept scaling meanwhile, so what it runs is looked at again.
            var reason = reloadRefusal(for: replacement.config)
            if reason == nil { reason = await lostForgeRefusal(for: replacement) }
            if let reason {
                await replacement.abandonStart()
                return .refused(reason)
            }
        }
        let startIsDue = startRetry.withLock { $0 != nil }
        await detachKeepingInstances()
        // A pass that was still spawning while this engine detached can have added one more.
        if wasRunning, let reason = reloadRefusal(for: replacement.config) {
            await replacement.abandonStart()
            markRunning()
            await launch()
            return .refused(reason)
        }
        if wasRunning {
            replacement.runState.withLock { $0.drainHold = drainHold }
            await replacement.launch()
            if wasPaused { await replacement.setPaused(true) }
        } else {
            replacement.runState.withLock { $0.stopped = stopped }
            // This fleet was still trying to start. The new config may be what it needed, so try at once.
            if startIsDue, !stopped { replacement.scheduleStartRetry(after: .zero) }
        }
        return .handedOver(wasRunning: wasRunning, wasPaused: wasPaused)
    }

    /// Wait for cancelled lifecycle tasks to exit, up to `timeout`. Shell
    /// commands ignore cancellation (they end on their own timeout), so a
    /// task blocked in one may outlive the bound; it then exits at its next
    /// cancellation check without touching the store, and the wait must not
    /// stall the reload RPC for the length of a registration script.
    func drain(_ tasks: [Task<Void, Never>], timeout: Duration) async {
        guard !tasks.isEmpty else { return }
        // A task group would wait for every child at scope exit (and awaiting
        // an unstructured task's value ignores cancellation), so race two
        // unstructured waiters and resume on whichever finishes first.
        let finished = Locked(0)
        let waiters = Locked<[Task<Void, Never>]>([])
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let pending = Locked<CheckedContinuation<Void, Never>?>(continuation)
            let resumeOnce: @Sendable () -> Void = {
                pending.withLock { slot in
                    defer { slot = nil }; return slot
                }?.resume()
            }
            let all = Task {
                for task in tasks {
                    await task.value
                    finished.withLock { $0 += 1 }
                }
                resumeOnce()
            }
            let timer = Task {
                do {
                    try await Task.sleep(for: timeout)
                    resumeOnce()
                } catch is CancellationError {
                    // The timer is cancelled once the wait is over; the slot
                    // has already been resumed, so there is nothing to do.
                    return
                } catch {
                    // A sleep failure must not stall the reload RPC.
                    resumeOnce()
                }
            }
            waiters.withLock { $0 = [all, timer] }
        }
        // The timer is the only waiter worth cancelling; the other ends with its tasks.
        waiters.withLock { $0.last }?.cancel()
        let stragglers = tasks.count - finished.withLock { $0 }
        if stragglers > 0 {
            Log.warn(
                "engine", "\(stragglers) lifecycle task(s) still in a shell command after detach; they exit on return")
        }
    }

    /// Logs each named container pool whose shape is larger than the whole budget the pools share: the scale plan
    /// never starts one, so its jobs would wait without a word otherwise. `kinhin doctor` reports the same.
    func warnAboutUnfittableContainerPools(_ snapshot: Router.Snapshot) {
        // A borrowing pool may grow past its share, up to the host.
        guard let budget = snapshot.borrow?.usable ?? snapshot.containerBudget, snapshot.containerBudget != nil
        else { return }
        for pool in config.activeContainer?.enabledPools ?? []
        where budget.count(cpu: pool.cpus, memoryGB: pool.memoryGB) == 0 {
            Log.warn(
                "engine",
                "container pool \(pool.name) (\(pool.cpus) CPU, \(pool.memoryGB) GB) can never start: the Apple "
                    + "container budget is \(budget.cpu) CPU, \(budget.memoryGB) GB")
        }
    }

    /// Swap in routing state from a freshly loaded config: the routing model
    /// (pools + routes), the capacity partition, the pool set, the named
    /// `images:` entries, the `projects:` rules and the `min_idle` floors. Callable while running —
    /// the next reconcile demand-buckets and spawns against the new shapes
    /// without a restart. Existing records keep their assigned runtime until
    /// they finish (teardown is per-record), so no instance is disrupted
    /// mid-job.
    ///
    /// Scope: routing, the label/image/project tables and the `min_idle` floors. A container-image
    /// change or a runtime's shape lives in the runtime instance (fixed per
    /// engine) and still needs a daemon restart.
    public func applyReloaded(config newConfig: KinhinConfig, host: HostResources) {
        let snapshot = Router.Snapshot.make(config: newConfig, host: host)
        router.replace(with: snapshot)
        // Fleet label edits must reach the forges' demand queries too: each
        // forge swaps in whichever of the two label sets it filters by.
        forgeState.withLock { state in
            for (key, forge) in state.byPlatform {
                state.byPlatform[key] = forge.relabeled(
                    fleetLabels: snapshot.labels, servedLabels: snapshot.servedLabels)
            }
        }
        warnAboutUnfittableContainerPools(snapshot)
        let poolNames = snapshot.model.pools.keys.map(\.rawValue).sorted().joined(separator: ", ")
        let capNote = snapshot.caps.isEmpty ? "fleet cap" : "partitioned caps"
        Log.info("engine", "routing reloaded (pools: \(poolNames), \(capNote))")
        // New routes and labels re-bucket demand now, not after an idle backoff.
        pollSoon()
    }
}
