import Foundation

// MARK: - Healing (the engine's side of `HealingAgent`)

extension FleetEngine: HealingActions {
    /// Setup checks the agent acts on: runtimes and images. Tokens come from the
    /// account alerts, and config/CLT/architecture problems stop a fleet long
    /// before it could heal anything.
    static let healingSetupChecks: Set<String> = [
        "tart", "tart-rollback", "image", "base-image", "container-cli", "container-kernel", "container-image",
        "docker-cli", "docker-image", "host-agent",
    ]

    // MARK: Public API

    /// The whole healing journal and policy (a status poll carries only its
    /// open entries and recent history).
    public func healingStatus() async -> HealingSnapshot {
        await healing.currentSnapshot()
    }

    /// Carries out a fix waiting for approval (in the background).
    public func approveHealing(id: String) async throws {
        try await healing.approve(id, actions: self)
    }

    /// Closes a pending or surfaced healing event.
    public func dismissHealing(id: String) async throws {
        try await healing.dismiss(id, actions: self)
    }

    /// Starts the agent's loop with the fleet (`launch()`).
    func startHealing() async {
        healing.startLoop { [weak self] in
            guard let self else { return false }
            await self.healing.pass(actions: self)
            return true
        }
        await healing.publish(self)
    }

    // MARK: Signals

    func healingSignals(now: Date) async -> [HealingSignal] {
        var signals: [HealingSignal] = []
        for alert in await statusBox.get().alerts ?? [] {
            if let signal = Self.healingSignal(fromAlert: alert) { signals.append(signal) }
        }
        signals += store.all.filter { $0.phase == .deleting && $0.error != nil }.map { record in
            HealingSignal(
                kind: .teardownStuck, subject: record.id,
                detail: "instance \(record.id) could not be removed: \(record.error ?? "unknown error")")
        }
        signals += await spawnFailureSignals(now: now)
        signals += imageUpdateSignals()
        signals += hostPressureSignals(now: now)
        if let idle = await fleetIdleSignal(now: now) { signals.append(idle) }
        // The setup checklist spawns processes and reads the Keychain: run it once, then again only while it
        // reported problems (to see them fixed) or runners keep failing (to learn why), at most once a probeTTL.
        let cached = healing.cachedProbe("setup")
        if cached == nil || cached?.value.isEmpty == false || signals.contains(where: { $0.kind == .spawnFailures }) {
            signals += await healing.probe("setup", now: now) { await setupSignals() }
        }
        // One signal per problem: the first source wins.
        var seen: Set<String> = []
        return signals.filter { seen.insert($0.key).inserted }
    }

    /// Host CPU or RAM that has stayed over the threshold for the whole window. Each pass takes one host sample
    /// (the CPU reading is a delta since the previous pass, so the first pass reads nothing).
    func hostPressureSignals(now: Date) -> [HealingSignal] {
        let sustained = hostPressure.withLock { $0.record(hostUsage.sample(), now: now) }
        return sustained.sorted { $0.rawValue < $1.rawValue }.map { resource in
            let what = resource == .cpu ? "CPU" : "memory"
            return HealingSignal(
                kind: .hostPressure, subject: resource.rawValue,
                detail: "host \(what) has stayed above \(Int(HostPressureWindow.defaultThreshold))% for "
                    + "\(Int(HostPressureWindow.defaultWindow / 60)) minutes")
        }
    }

    /// A queue read older than this is not trusted as "empty" (the idle poll runs about once a minute).
    static let queueFreshness: TimeInterval = TimeInterval(PollCadence.idleInterval * 3)

    /// Whether the fleet has no job, no queued work it can see, and no spawn in flight. A forge whose queue read
    /// failed, a queue read older than `queueFreshness`, or a configured account with no attached forge (whose queue
    /// is not read at all) counts as unknown, so it is never idle. A job the forge says is running on an instance
    /// counts as work even when its record reads `.ready` (a persistent runner stays `.ready` while it works).
    func fleetIsIdle() async -> Bool {
        let detached = forgeState.withLock { state in
            config.accounts.contains { state.byPlatform[$0.name] == nil }
        }
        guard !detached else { return false }
        let status = await statusBox.get()
        let queueFailed = (status.alerts ?? []).contains { $0.source.hasPrefix("queue:") }
        let fresh = status.queuePolledAt.map { Date().timeIntervalSince($0) < Self.queueFreshness } ?? false
        let queued: Int? = queueFailed || !fresh ? nil : status.queuedJobs?.count
        let records = store.all
        let running = records.filter { $0.job != nil || $0.runningJobs?.isEmpty == false }.count
        return FleetIdleness.isIdle(phases: records.map(\.phase), queuedJobs: queued, runningJobs: running)
    }

    /// Whether some instance is running a job right now: a `.busy` record, or one the forge attributes a job to.
    var workIsRunning: Bool {
        store.all.contains { $0.phase == .busy || $0.job != nil || $0.runningJobs?.isEmpty == false }
    }

    /// Whether host CPU or RAM is sustained over the threshold right now (warm top-up pauses while it is).
    var hostUnderPressure: Bool { hostPressure.withLock { !$0.sustained.isEmpty } }

    /// Whether the warm pool stays empty because the idle reclaim emptied it in this idle episode. The hold ends,
    /// and is forgotten, as soon as the fleet is no longer idle.
    func idleReclaimHolds() async -> Bool {
        guard idleReclaimed.withLock({ $0 }) else { return false }
        if await fleetIsIdle() { return true }
        idleReclaimed.withLock { $0 = false }
        return false
    }

    /// Takes one instance out of the pool for deletion, atomically: only a `.warm` or `.ready` record is moved to
    /// `.deleting`, so a concurrent `claimWarm` (which needs `.warm`) cannot claim it afterwards. Returns the phase
    /// it had, so a reclaim that does not go ahead can put it back; nil when nothing was reserved.
    func reserveForReclaim(_ id: String) -> VMPhase? {
        // Marked before the phase changes, so no reconcile pass can see `.deleting` for it without the mark.
        deletes.withLock { _ = $0.reclaiming.insert(id) }
        var previous: VMPhase?
        _ = store.update(id: id) { record in
            guard record.phase == .warm || record.phase == .ready else { return }
            previous = record.phase
            record.phase = .deleting
        }
        if previous == nil { releaseReclaim(id) }
        return previous
    }

    /// Hands an instance back to the reconcile pass once the reclaim is done with it.
    func releaseReclaim(_ id: String) {
        deletes.withLock { _ = $0.reclaiming.remove(id) }
    }

    /// Removes the forge registrations of `id`'s runners before its VM is torn down. Once a registration is gone the
    /// runner cannot be assigned a job, so the teardown no longer races an assignment. A busy runner, or a list or
    /// removal that fails, throws: `deleteVMRecord`'s own cleanup ignores failures, so it cannot be used here.
    func clearRegistrations(of id: String) async throws {
        let attached = forgeState.withLock { Array($0.byPlatform.values) }
        for forge in attached {
            let runners = try await runnerDirectory.freshRunners(of: forge).filter {
                $0.name == id || $0.name.hasPrefix("\(id)-r")
            }
            if runners.contains(where: \.busy) { throw RegistrationClearance.busy }
            for runner in runners {
                try await forge.deleteRunner(id: runner.id)
            }
        }
    }

    /// The fleet has stayed idle for `healing.idle_grace` seconds and has idle instances or leftover VMs to reclaim.
    /// Raised only while the fleet stays idle: the idle clock restarts the moment work returns, and the signal's
    /// budget clears with it (the healing agent forgets a pair whose problem is no longer live). Once nothing is
    /// left to reclaim the clock restarts too, so instances that appear later are not reclaimed at once by an episode
    /// whose grace period (and reclaim) already ran.
    func fleetIdleSignal(now: Date) async -> HealingSignal? {
        let grace = config.healing.idleGrace
        guard config.healing.idleReclaim != .off, await fleetIsIdle() else {
            idleSince.withLock { $0 = nil }
            idleReclaimed.withLock { $0 = false }
            return nil
        }
        let since = idleSince.withLock { state -> Date in
            if let state { return state }
            state = now
            return now
        }
        guard now.timeIntervalSince(since) >= TimeInterval(grace) else { return nil }
        let reclaimable = store.all.contains { $0.phase == .ready || $0.phase == .warm }
        if !reclaimable {
            guard await !leftoverVMs().isEmpty else {
                // Nothing to reclaim: this episode is done, and the next one starts its own grace period.
                idleSince.withLock { $0 = nil }
                return nil
            }
        }
        return HealingSignal(
            kind: .fleetIdle,
            detail: "the fleet has been idle for \(grace / 60) minute(s); idle instances can be reclaimed")
    }

    /// Tart VMs kinhin made that no record tracks: runners a previous daemon left behind. Base and named images are
    /// never included, and neither are image-bake scratch VMs: a bake can run in another process (`kinhin prepare`,
    /// the app) that this daemon cannot see, so a scratch VM may belong to a bake in progress. The next bake's own
    /// sweep and `kinhin cleanup` remove the ones a killed bake left.
    func leftoverVMs() async -> [String] {
        // A listing that fails means no leftovers this pass, which is the safe answer.
        let plan = try? await CleanupPlan.plan(
            targets: CleanupPlan.Targets(vms: true), tart: tart, baseImage: config.image,
            namedImages: config.images.map(\.name), cacheRoot: URL(fileURLWithPath: "/"))
        // Read after the listing: a record created while it ran tracks its VM, which is then not a leftover.
        let tracked = Set(store.all.map(\.id))
        return (plan?.vms ?? []).filter { !tracked.contains($0) && !$0.hasPrefix(ImagePreparer.scratchPrefix) }
    }

    /// The idle reclaim: deletes every ready and warm instance, plus any leftover VM no record tracks, but only while
    /// the fleet is idle. Ready instances all get the scale-down forge re-check first, and any busy or unconfirmed one
    /// stops the whole reclaim before anything is deleted. Each instance is reserved, its forge registrations are
    /// removed, and only then is its VM torn down, with the fleet re-checked before each one. A fleet that is busy is
    /// deferred, not an attempt.
    func reclaimIdleInstances() async throws -> String {
        guard await fleetIsIdle() else {
            throw EngineError.healingDeferred("the fleet is busy; nothing reclaimed (retried after the cooldown)")
        }
        let candidates = store.all.filter { $0.phase == .ready || $0.phase == .warm }
        let leftovers = await leftoverVMs()
        guard !candidates.isEmpty || !leftovers.isEmpty else { return "no idle instances to reclaim" }
        for record in candidates where record.phase == .ready {
            guard await confirmIdleForScaleDown(record.id) else {
                throw EngineError.healingDeferred("a runner took a job during the reclaim; nothing reclaimed")
            }
        }
        var removed: [String] = []
        var retained: [String] = []
        var busy = false
        // The warm pool is not refilled behind the reclaim's back while it runs, nor for the rest of the idle episode
        // once it removed something (see `idleReclaimHolds`).
        let alreadyHeld = idleReclaimed.withLock { held in
            defer { held = true }
            return held
        }
        defer {
            if removed.isEmpty, !alreadyHeld { idleReclaimed.withLock { $0 = false } }
        }
        for record in candidates {
            guard await fleetIsIdle() else { break }
            guard let previous = reserveForReclaim(record.id) else { continue }
            defer { releaseReclaim(record.id) }
            do {
                try await clearRegistrations(of: record.id)
            } catch RegistrationClearance.busy {
                // A runner took a job after its confirmation: keep it, and leave the rest of the pool alone.
                updateRecord(record.id) { $0.phase = .busy }
                busy = true
                break
            } catch let cancelled as CancellationError {
                updateRecord(record.id) { $0.phase = previous }
                throw cancelled
            } catch {
                Log.warn(record.id, "keeping: could not clear its runner registrations (\(error.localizedDescription))")
                updateRecord(record.id) { $0.phase = previous }
                retained.append(record.id)
                break
            }
            await deleteVMRecord(id: record.id, reason: "healing: host pressure while the fleet is idle")
            // A record still in the store after the teardown is one that could not be removed, not a reclaim.
            if store.all.contains(where: { $0.id == record.id }) {
                retained.append(record.id)
            } else {
                removed.append(record.id)
            }
        }
        // Leftover VMs have no record, so nothing else can be using them: stop and delete them like any VM.
        for vm in leftovers where !busy {
            guard await fleetIsIdle() else { break }
            // A record that took the name since the listing owns the VM now.
            guard !store.all.contains(where: { $0.id == vm }) else { continue }
            do {
                do {
                    try await tart.stop(name: vm)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // Not running (or already stopped) is what the delete wants, so a failed stop is ignored.
                }
                try await tart.delete(name: vm)
                removed.append(vm)
            } catch let cancelled as CancellationError {
                throw cancelled
            } catch {
                Log.warn(vm, "could not remove leftover VM (\(error.localizedDescription))")
                retained.append(vm)
            }
        }
        if !removed.isEmpty { pollSoon() }
        if !retained.isEmpty {
            throw EngineError.healingFailed(
                "could not remove \(retained.joined(separator: ", ")); removed \(removed.count) idle instance(s)")
        }
        if removed.isEmpty {
            if busy { throw EngineError.healingDeferred("a runner took a job during the reclaim; nothing reclaimed") }
            return "no idle instances to reclaim"
        }
        let rest = busy ? "; a runner took a job, so the rest was left in place" : ""
        return "reclaimed \(removed.count) idle instance(s): \(removed.joined(separator: ", "))\(rest)"
    }

    /// The problems status alerts describe. The engine's own retries (spawn
    /// backoff, orphans) and the agent's own alert are not problems to heal
    /// from here.
    static func healingSignal(fromAlert alert: FleetStatusAlert) -> HealingSignal? {
        let source = alert.source
        let message = alert.message
        if source == "disk" { return HealingSignal(kind: .diskPressure, detail: message) }
        if source == "credentials" { return HealingSignal(kind: .credentials, detail: message) }
        if source == "reconcile" { return HealingSignal(kind: .reconcileFailing, detail: message) }
        if source.hasPrefix("account:") {
            let account = String(source.dropFirst("account:".count))
            return HealingSignal(
                kind: .accountDetached, subject: account, detail: message,
                evidence: looksLikeAuthFailure(message) ? .authRejected : nil)
        }
        if source.hasPrefix("queue:") {
            return HealingSignal(
                kind: .queueUnreadable, subject: String(source.dropFirst("queue:".count)), detail: message)
        }
        return nil
    }

    /// A forge answer that only a new token fixes.
    static func looksLikeAuthFailure(_ message: String) -> Bool {
        let text = message.lowercased()
        // A rate limit also answers 403, and fixes itself.
        guard !text.contains("rate limit") else { return false }
        if ["unauthorized", "forbidden", "bad credentials", "authentication"].contains(where: { text.contains($0) }) {
            return true
        }
        // Status codes only as whole numbers: "14031" or a port is not a 401/403.
        return text.range(of: #"(?<![0-9])(401|403)(?![0-9])"#, options: .regularExpression) != nil
    }

    /// Runtimes held back by the spawn backoff, with what their health probe says.
    func spawnFailureSignals(now: Date) async -> [HealingSignal] {
        let failing = spawnBackoff.withLock { backoff in
            backoff.entries.filter { $0.value.failures >= SpawnBackoff.threshold }
        }
        var signals: [HealingSignal] = []
        for (runtime, entry) in failing.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let detail = "\(runtime.rawValue) runners failed to start \(entry.failures) times: \(entry.lastReason)"
            let evidence = await healing.probeEvidence(runtime.rawValue, now: now) { await probeHealth(runtime) }
            signals.append(
                HealingSignal(kind: .spawnFailures, subject: runtime.rawValue, detail: detail, evidence: evidence))
        }
        return signals
    }

    /// What a runtime's prerequisites say about repeated spawn failures.
    func probeHealth(_ runtime: RuntimeID) async -> HealingSignal.Evidence? {
        if runtime == .tart {
            switch await healingHost.tartHealth(config) {
            case .healthy: return nil
            case .missing: return .runtimeMissing
            case .killedOnLaunch: return .tartKilledOnLaunch
            case .broken: return .tartBroken
            }
        }
        guard let instance = runtimesByRuntime[runtime] else { return nil }
        switch await instance.health() {
        case .ready: return nil
        case .missing: return .runtimeMissing
        case .broken(let reason):
            return runtime == .appleContainer && reason.contains("not running")
                ? .containerSystemStopped : .runtimeBroken
        }
    }

    /// Setup checks about tart and its images, which only matter to a fleet that runs Tart VMs.
    static let tartSetupChecks: Set<String> = ["tart", "tart-rollback", "image", "base-image"]

    /// Whether any work can land on Tart: it is the default pool, a route
    /// names it, or named images or a warm pool need it. (Explicit routing
    /// always lists a tart pool; that alone does not make a Docker fleet need tart.)
    var tartInUse: Bool { router.snapshot.usesTart(warmPool: config.warmPool) }

    func setupSignals() async -> [HealingSignal] {
        let tart = tartInUse
        return await healingHost.setupChecks(config)
            .filter { !$0.ok && $0.action != nil && Self.healingSetupChecks.contains($0.id) }
            .filter { tart || !Self.tartSetupChecks.contains($0.id) }
            .map { check in
                HealingSignal(
                    kind: .setupCheck, subject: check.id, detail: "\(check.title): \(check.detail)",
                    setupAction: check.action)
            }
    }

    // MARK: Context for the advisor

    func healingContext(for signal: HealingSignal) -> String {
        let entries = Log.snapshot(limit: 300).filter { entry in
            guard entry.level != "debug" else { return false }
            guard let subject = signal.subject else { return entry.level != "info" }
            return entry.component == subject || entry.message.contains(subject)
        }
        let lines = entries.suffix(40).map { "\($0.level) \($0.component): \($0.message)" }
        let text = LogRedactor.redact(lines.joined(separator: "\n"))
        // The on-device model's window is a few thousand tokens.
        return String(text.suffix(3000))
    }

    var healingPlaybookContext: HealingPlaybook.Context {
        HealingPlaybook.Context(
            cacheAutoPrune: ToolchainCachePolicy(from: config.toolchainCache).autoPrune,
            idleReclaim: config.healing.idleReclaim)
    }

    // MARK: Fixes

    func perform(_ fix: Remediation) async throws -> String {
        switch fix.kind {
        case .recycleInstance:
            guard let id = fix.subject, store.all.contains(where: { $0.id == id }) else {
                return "the record was already gone"
            }
            await deleteVMRecord(id: id, reason: "healing: instance gone")
            if let left = store.all.first(where: { $0.id == id }) {
                throw EngineError.healingFailed("could not remove \(id): \(left.error ?? "teardown failed")")
            }
            pollSoon()
            return "removed \(id); a replacement starts if work is waiting"
        case .retryForgeAttach:
            await retryDetachedForgesNow()
            guard let account = fix.subject else { return "retried every detached account" }
            guard forges[account] != nil else {
                throw EngineError.healingFailed("account \(account) is still detached")
            }
            return "re-attached account \(account)"
        case .pruneToolchainCache:
            let detail = try await healingHost.pruneToolchainCache(config)
            await pruneProjectImages()
            return detail
        case .startContainerSystem:
            return try await healingHost.startContainerSystem()
        case .pruneImages:
            return try await healingHost.pruneImages(config, store.all)
        case .repairRuntime:
            guard let runtime = fix.subject.flatMap(RuntimeID.init(rawValue:)) else {
                throw EngineError.healingFailed("no runtime named for the repair")
            }
            return try await healingHost.repairRuntime(runtime)
        case .repairTart:
            return try await healingHost.repairTart(config)
        case .updateImage:
            guard let image = fix.subject else { throw EngineError.healingFailed("no image named for the update") }
            return try await updateImage(image)
        case .reclaimIdleInstances:
            return try await reclaimIdleInstances()
        case .replaceToken, .prepareImage, .inspectInstance, .reviewSetup:
            throw EngineError.healingFailed("\(fix.summary) is yours to do; kinhin never does it on its own")
        }
    }

    // MARK: Publishing

    func publish(_ snapshot: HealingSnapshot, alert: String?) async {
        recordHealingTelemetry(snapshot)
        await statusBox.modify { status in
            status.healing = snapshot
            status.setAlert("healing", alert)
        }
    }
}

/// Why a reclaim could not clear an instance's runner registrations: a runner on it is busy.
private enum RegistrationClearance: Error {
    case busy
}
