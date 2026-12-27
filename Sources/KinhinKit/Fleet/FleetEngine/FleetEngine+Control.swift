import Foundation

// MARK: - Control (start/stop, cache sweep, pause, status)

extension FleetEngine {
    public func start() async {
        let alreadyRunning = runState.withLock { state -> Bool in
            let was = state.running
            state.running = true
            state.stopped = false
            return was
        }
        guard !alreadyRunning else { return }
        guard await prepareStart() else {
            await alertStartupFailure()
            return
        }
        // A stop() that landed while the forges were being verified wins:
        // launching now would resurrect a fleet the caller just stopped.
        guard running else { return }
        await launch()
    }

    /// Set the run flag without starting anything — the daemon's rebuild
    /// calls this before `prepareStart()`, mirroring what `start()` does.
    func markRunning() {
        runState.withLock { $0.running = true }
    }

    /// First half of `start()`: verify and attach every configured forge.
    /// Returns false (engine left stopped, reason in lastError) when no forge
    /// is usable. Spawns nothing and touches no instance, so the daemon's
    /// config rebuild can run it while the previous engine still owns the
    /// fleet. Callers must have set `running = true` first.
    func prepareStart() async -> Bool {
        // One engine per host: a second would run its own store and tear this one's instances down as orphans.
        do {
            try claimHost?()
            hostClaimRefused.withLock { $0 = false }
        } catch {
            hostClaimRefused.withLock { $0 = true }
            let message =
                (error as? Daemon.DaemonError) == .alreadyRunning
                ? "another kinhin engine (daemon or app) already owns this host's fleet; not starting a second"
                : "could not claim the host's engine lock: \(error.localizedDescription)"
            Log.error("engine", "startup blocked: \(message)")
            await statusBox.modify { $0.setAlert("startup", message) }
            runState.withLock { $0.running = false }
            return false
        }
        if let platform = config.docker?.platform, platform.isEmulated {
            Log.warn("engine", LinuxPlatform.emulationNotice)
        }
        if let container = config.container, container.effectivePools.contains(where: { $0.platform.isEmulated }) {
            Log.warn("engine", LinuxPlatform.containerEmulationNotice)
        }
        // One-line reproducibility nudge: base_image is set but not pinned,
        // so the next prepare may bake different bits than the last one.
        // The default (no key) is never nagged about.
        if let drift = TartBaseImage.mutableTagWarning(for: config.baseImage) {
            Log.warn("engine", "base image \(drift)")
        }

        // Verify each forge can manage its runners BEFORE spawning anything
        // — a forbidden token otherwise surfaces as per-VM registration
        // failures (and deleted VMs) instead of a clear answer. The primary
        // GitHub account's construction-time forge is an unverified
        // placeholder: detach it so the verified account attach below is the
        // real gate. A failing account is detached with its reason in
        // lastError; the fleet only refuses to start when NO forge is usable.
        if let primary = config.primaryGitHub {
            _ = forgeState.withLock { $0.byPlatform.removeValue(forKey: primary.name) }
        }
        await attachAccountsIfNeeded()
        if !detachedAccounts().isEmpty {
            // Failed accounts retry on the backoff schedule (30s, doubling),
            // not on the next reconcile pass.
            forgeState.withLock {
                $0.retry.scheduleNext(after: ForgeRetryState.initialDelay, now: Date())
            }
        }
        let attachedCount = forgeState.withLock { $0.byPlatform.count }
        guard attachedCount > 0 else {
            let problem = await statusBox.get().lastError
            let message = problem ?? "no forge configured — declare at least one accounts: entry"
            Log.error("engine", "startup blocked: \(message)")
            await statusBox.modify { $0.setAlert("startup", message) }
            runState.withLock { $0.running = false }
            return false
        }
        // An earlier failed start is over; `Daemon.restart` reads this alert to tell it from a stop.
        await statusBox.modify { $0.setAlert("startup", nil) }
        return true
    }

    /// Second half of `start()`: adopt surviving instances and begin
    /// reconciling. Run only after `prepareStart()` succeeded — and, on a
    /// config rebuild, only after the previous engine detached, so no
    /// instance is ever driven by two engines at once.
    func launch() async {
        for note in config.strictSharingNotes { Log.warn("engine", note) }
        let served = forgeState.withLock { $0.byPlatform.keys.sorted().joined(separator: " + ") }
        Log.info("engine", "starting fleet engine for \(served) (capacity cap: \(capacity.maxConcurrent))")
        // The store was read at construction. On a hand-over the previous engine kept writing until it
        // detached, so what is on disk now is newer: adopt that, not the stale copy (which would lose the
        // platform and image of every record created in between).
        store.reload()
        runStamp?.mark()
        await recoverIfNeeded()
        await startAttachedListeners()
        startCachePruneSweepIfNeeded()
        startImageUpdateChecksIfNeeded()
        let task = Task { [weak self] () -> Void in
            guard let self else { return }
            await self.reconcileLoop()
        }
        reconcileTask = task
        await startHealing()
        startAlerting()
    }

    public func stop() async {
        runState.withLock {
            $0.running = false
            $0.stopped = true
        }
        Log.info("engine", "stopping fleet engine")
        healing.stopLoop()
        stopAlerting()
        await statusBox.modify { $0.setAlert("startup", nil) }
        reconcileTask?.cancel()
        reconcileTask = nil
        cachePruneTask?.cancel()
        cachePruneTask = nil
        stopImageUpdateChecks()
        // A token replaced while stopped must not survive into the next run
        // via the cache (minted under the old PAT's authority).
        invalidateRegistrationTokens()
        await stopAttachedListeners()
        // An engine the host lock refused never owned the fleet: the store's instances are the owner's.
        guard !hostClaimRefused.withLock({ $0 }) else { return }
        // Nor may one that never started delete them while another process holds the lock.
        do {
            try claimHost?()
        } catch {
            Log.info("engine", "leaving instances alone: \(error.localizedDescription)")
            return
        }
        await deleteAllActiveVMs()
        instanceLedger?.withdrawFleetTickets()
        // Only now that nothing is left running; a start that landed meanwhile keeps the stamp.
        if !running { runStamp?.clear() }
    }

    // MARK: - Cache maintenance

    /// How often the host cache and the derived images are swept.
    static let cacheSweepInterval: TimeInterval = 86_400

    /// Daily host-cache sweep while the fleet runs. The first one runs at
    /// launch when the sweep marker says one is due, so an app that restarts
    /// (or an engine rebuilt by every config change) more often than daily
    /// still sweeps. Failures log and are ignored — pruning must never
    /// disturb scaling. The pruner's grace window keeps it from racing any
    /// in-flight download or install.
    func startCachePruneSweepIfNeeded() {
        guard Self.needsCacheSweep(config: config, telemetryEnabled: telemetry.isEnabled) else { return }
        cachePruneTask = Task { [weak self] () -> Void in
            while !Task.isCancelled {
                guard let self else { return }
                await self.runCacheSweep()
                do {
                    try await Task.sleep(for: .seconds(Self.cacheSweepInterval))
                } catch is CancellationError {
                    return  // engine stopped: the sweep task ends
                } catch {
                    Log.warn("engine", "cache sweep sleep failed: \(error.localizedDescription)")
                    return
                }
            }
        }
        // `stop()` may have run between the caller's check and this assignment; its cancel would have missed the task.
        if !runState.withLock({ $0.running }) {
            cachePruneTask?.cancel()
            cachePruneTask = nil
        }
    }

    /// Whether the daily sweep has anything to do: the toolchain cache to prune, project images to prune, Tart's
    /// pull cache bounded by `tart_cache:`, or telemetry, which measures the cache too (`kinhin.cache.size`).
    static func needsCacheSweep(config: KinhinConfig, telemetryEnabled: Bool) -> Bool {
        ToolchainCachePolicy(from: config.toolchainCache).autoPrune || !config.projects.isEmpty
            || (config.tartCache?.isBounded ?? false) || telemetryEnabled
    }

    /// One sweep, skipped when the marker says the last one was recent. The
    /// tree walk is synchronous file I/O, so it runs detached at utility
    /// priority instead of holding a cooperative-pool thread. `tartPrune`
    /// applies `tart_cache:` (tests pass one with a fake tart and pull guard).
    func runCacheSweep(
        pruner: ToolchainCachePruner = ToolchainCachePruner(),
        tartPrune: @Sendable (KinhinConfig) async throws -> String? = { try await TartCachePrune.run(config: $0) }
    ) async {
        guard pruner.isSweepDue(minInterval: Self.cacheSweepInterval) else { return }
        await pruneProjectImages()
        let policy = ToolchainCachePolicy(from: config.toolchainCache)
        let root = pruner.cacheRoot
        // The walk that prunes also measures; with auto-prune off the sweep still measures, once a day, so the
        // size gauge never costs a walk per reconcile pass.
        let (report, size) = await Task.detached(priority: .utility) { () -> (ToolchainPruneReport?, Int64?) in
            let pruner = ToolchainCachePruner(cacheRoot: root)
            guard policy.autoPrune else { return (nil, pruner.measuredBytes()) }
            let report = pruner.prune(policy: policy, minInterval: Self.cacheSweepInterval)
            return (report, report.remainingBytes)
        }.value
        noteCacheSweep(report: report, totalBytes: size)
        // Tart's own pull cache, on the same daily cadence: bounded by `tart_cache:` only, never by default.
        do {
            if let detail = try await tartPrune(config) { Log.info("engine", detail) }
        } catch let deferred as TartCachePrune.Deferred {
            Log.info("engine", "Tart's OCI cache prune \(deferred.localizedDescription)")
        } catch {
            Log.warn("engine", "could not prune Tart's OCI cache: \(error.localizedDescription)")
        }
    }

    // MARK: - Pause and status

    public func setPaused(_ value: Bool) async {
        runState.withLock { $0.paused = value }
        // A resume acts on the queue right away, not after an idle backoff.
        if !value { pollSoon() }
        Log.info("engine", value ? "paused (no new VMs will be started)" : "resumed")
    }

    /// Holds back new instances (draining) or lifts that hold. A hold with a `lease` lifts itself unless this is
    /// called again within it.
    public func setDraining(_ value: Bool) async {
        await setDraining(value, lease: nil)
    }

    func setDraining(_ value: Bool, lease: Duration?) async {
        let hold = value ? DrainHold(expires: lease.map { SuspendingClock.now + $0 }) : nil
        let was = runState.withLock { state in
            defer { state.drainHold = hold }
            return state.draining
        }
        if !value { pollSoon() }
        // A renewal says nothing new.
        guard was != value else { return }
        Log.info("engine", value ? "draining (no new VMs while a restart is due)" : "drain lifted")
    }

    /// `includeUsage: false` skips the CPU/RAM sampling (a caller that shows
    /// neither, such as the menu bar render, does not pay for it).
    public func status(includeUsage: Bool = true) async -> FleetStatus {
        var status = await statusBox.get()
        // Records live in the store and the run flags in `runState`; derive
        // them on read so a snapshot can never disagree with either.
        status.records = store.all
        if includeUsage {
            let usage = await usageSampler.snapshot(for: status.records)
            status.host = usage.host
            for index in status.records.indices {
                status.records[index].usage = usage.byInstance[status.records[index].id]
            }
        }
        let state = runState.withLock { $0 }
        status.running = state.running
        status.paused = state.paused
        status.draining = state.draining
        status.runtime = runtime.id.rawValue
        status.forges = forges.sorted { $0.key < $1.key }
            .map { AttachedForge(account: $0.key, forge: $0.value.id, attributesByRepo: $0.value.attributesByRepo) }
        // The UI surfaces this while paused so a deliberate pause doesn't
        // read as stuck — including when the queue gets re-checked.
        status.autoResume = config.autoResume
        status.pollInterval = config.pollInterval
        let runtimeCaps = capsByRuntime
        if !runtimeCaps.isEmpty {
            var caps: [String: String] = [:]
            for (id, cap) in runtimeCaps {
                caps[id.rawValue] = String(cap)
            }
            status.capacityByRuntime = caps
        }
        return status
    }

    /// Manually delete one VM (from the UI). Reconcile will scale back up if
    /// demand still exists; the user should pause first to hold the fleet down.
    ///
    /// Throws `EngineError.unknownVM` for an id that is malformed or not in
    /// the store: the delete also removes same-named forge runners and stops
    /// the VM by name, so it must never run on an arbitrary string.
    public func deleteVM(id: String) async throws {
        guard VMRecord.isValidID(id), store.all.contains(where: { $0.id == id }) else {
            throw EngineError.unknownVM(id)
        }
        Log.info("engine", "manual delete of \(id)")
        await deleteVMRecord(id: id, reason: "manual delete")
    }

    /// Requeue the queued jobs of one forge: drop the pending work and ask
    /// the forge for a fresh set, so reconcile re-spawns the jobs. `forge` is
    /// the account name of the target; org-scoped forges fall back to every
    /// repo the token can see.
    public func requeueQueuedJobs(for forge: ForgeID) async throws {
        guard let target = forges[forge.rawValue] as? any ForgeWithQueuedJobs else {
            throw EngineError.forgeNotFound(forge)
        }
        try await target.userRequeueQueuedJobs()
    }

    /// Mark the queued jobs of one forge as skipped: the reconcile pass
    /// drops the matching jobs from the re-synced set, so the queue drains.
    public func skipQueuedJobs(for forge: ForgeID) async throws {
        guard let target = forges[forge.rawValue] as? any ForgeWithQueuedJobs else {
            throw EngineError.forgeNotFound(forge)
        }
        try await target.userSkipQueuedJobs()
    }

    /// "Run next": make the scale plan start the next instance for this queued job's runtime first. The forge
    /// still decides which job a runner takes, so this biases VM allocation and does not reorder the queue.
    /// `id` is a queued job's id (`FleetJobsReport.Entry.id`), or any unambiguous prefix of one.
    ///
    /// Pins are ordered: the first pinned job's runtime gets the next instance, then the second's. A new pin goes
    /// last unless `index` (0-based among the pins) places it; pinning an already pinned job moves it there, which
    /// is how the Fleet tab's drag and drop reorders them.
    public func pinQueuedJob(id: String, at index: Int? = nil) async throws {
        let job = try await resolveQueuedJob(id)
        guard let jobID = job.id else { throw EngineError.unknownQueuedJob(id) }
        queuePins.withLock { pins in
            pins.removeAll { $0 == jobID }
            pins.insert(jobID, at: min(max(index ?? pins.count, 0), pins.count))
        }
        await republishPins()
        Log.info("engine", "pinned queued job \(jobID) (\(job.name)) to run next on \(job.pool ?? "?")")
        pollSoon()
    }

    /// Clear a "run next" pin: the exact id of a queued job clears only that job's pin; any other id clears the one
    /// pin it is a prefix of. Unpinning a job that is not pinned (or has left the queue) is not an error; an empty or
    /// ambiguous id is.
    public func unpinQueuedJob(id: String) async throws {
        let queued = Set(await statusBox.get().queuedJobs?.compactMap(\.id) ?? [])
        try queuePins.withLock { pins in pins = try Self.pins(pins, clearing: id, queuedIDs: queued) }
        await republishPins()
        pollSoon()
    }

    /// Shows a pin change in the status at once, before the next poll.
    private func republishPins() async {
        let pins = queuePins.withLock { $0 }
        await statusBox.modify { status in
            guard let list = status.queuedJobs else { return }
            status.queuedJobs = Self.reordered(list, pinned: pins)
        }
    }

    /// `pins` without the one `id` names. An id that is exactly a pin or exactly a queued job (`queuedIDs`) is taken
    /// as that job and never as a prefix, so clearing `github#7` leaves `github#77` pinned whether or not `github#7`
    /// is. Any other id clears the single pin it is a prefix of. No match changes nothing; an empty id or a prefix
    /// of several pins throws.
    static func pins(_ pins: [String], clearing id: String, queuedIDs: Set<String> = []) throws -> [String] {
        guard !id.isEmpty else { throw EngineError.unknownQueuedJob(id) }
        if pins.contains(id) || queuedIDs.contains(id) { return pins.filter { $0 != id } }
        let matches = pins.filter { $0.hasPrefix(id) }
        guard matches.count <= 1 else { throw EngineError.unknownQueuedJob(id) }
        return pins.filter { !matches.contains($0) }
    }

    /// The queued job `id` names, by exact id or unambiguous prefix, from the last queue read.
    func resolveQueuedJob(_ id: String) async throws -> FleetJobsReport.Entry {
        guard !id.isEmpty else { throw EngineError.unknownQueuedJob(id) }
        let jobs = await statusBox.get().queuedJobs ?? []
        if let exact = jobs.first(where: { $0.id == id }) { return exact }
        let partial = jobs.filter { $0.id?.hasPrefix(id) == true }
        guard partial.count == 1, let job = partial.first else { throw EngineError.unknownQueuedJob(id) }
        return job
    }

    /// The queue with the `pinned` jobs marked and listed first, in pin order; the others return to first-in,
    /// first-out order by `position` (an earlier pin or unpin may have left them shuffled), and every job keeps its
    /// `position`.
    static func reordered(_ list: [FleetJobsReport.Entry], pinned: [String]) -> [FleetJobsReport.Entry] {
        var marked = list
        for index in marked.indices {
            marked[index].pinned = marked[index].id.map(pinned.contains) == true ? true : nil
        }
        let byID = Dictionary(
            marked.compactMap { entry in entry.id.map { ($0, entry) } }, uniquingKeysWith: { first, _ in first })
        let rest = marked.enumerated().filter { $0.element.pinned != true }
            .sorted { ($0.element.position ?? .max, $0.offset) < ($1.element.position ?? .max, $1.offset) }
            .map(\.element)
        return pinned.compactMap { byID[$0] } + rest
    }
}
