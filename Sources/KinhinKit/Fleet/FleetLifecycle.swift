import Foundation
import Yams

// FleetEngine — per-VM/container lifecycle.
extension FleetEngine {
    // MARK: - Lifecycle

    /// The instance whose lifecycle task is running the current code (nil
    /// outside a lifecycle task). `deleteVMRecord` reads it so a lifecycle
    /// deleting its own instance does not cancel itself mid-cleanup.
    @TaskLocal static var currentLifecycleID: String?

    func spawnLifecycle(for record: VMRecord) {
        spawnLifecycleTask(id: record.id) { [weak self] in
            await self?.runLifecycle(id: record.id)
        }
    }

    /// Binds a warm instance to `account` and registers it: the clone and boot are already done.
    func claimWarm(id: String, account: String) {
        if let record = store.all.first(where: { $0.id == id }), !satisfiesIsolation(record, account: account) {
            Log.warn(id, "not claiming warm instance for \(account): its isolation is weaker than that account needs")
            return
        }
        var claimed: VMRecord?
        store.update(id: id) { record in
            guard record.phase == .warm else { return }
            record.platform = account
            record.pooled = nil
            record.phase = .registering
            claimed = record
        }
        guard claimed != nil else { return }
        telemetry.add(.warmClaims, 1, metricAttributes(of: id))
        Log.info(id, "claimed warm instance for \(account)")
        spawnLifecycleTask(id: id) { [weak self] in
            await self?.runLifecycle(id: id, claimed: true)
        }
    }

    /// Re-enter an instance's lifecycle after a restart or engine hand-over.
    /// An instance that already registered (`ready`/`busy`) must not replay
    /// provisioning and registration: re-registering a classic runner removes
    /// it mid-job, and a scale-set JIT request for an existing runner name is
    /// rejected, which would fail the record and delete a busy VM. Those
    /// instances go straight back to watching their runner.
    func resumeLifecycle(for record: VMRecord) {
        // A warm instance is already booted and waits to be claimed: no task, nothing to replay.
        if record.phase == .warm { return }
        guard record.phase == .ready || record.phase == .busy, record.awaitingJob != true else {
            spawnLifecycle(for: record)
            return
        }
        let account = record.platform ?? ForgeID.github.rawValue
        guard let forge = forgeState.withLock({ $0.byPlatform[account] }) else {
            // Nothing to watch it with: the full lifecycle fails the record
            // ("no forge attached") and the normal cleanup removes it.
            spawnLifecycle(for: record)
            return
        }
        // The instance may be mid-job: stream its live output as a freshly registered one does. (A classic runner's
        // stream runs until the instance is deleted; an ephemeral one's ends with its exit watch below.)
        let adoptedRuntime = runtime(for: record)
        let adoptedID = record.id
        let adoptedIP = record.ip
        // The pin is on disk; without it (a file lost or changed) the live output and clean-up fail, not the check.
        if Self.builtMode(record) == .strict { adoptedRuntime.requireVerifiedConnections(to: adoptedID) }
        guestLogs.startTail(for: adoptedID) {
            Task {
                await adoptedRuntime.streamStepLogs(adoptedID, ip: adoptedIP, into: guestLogs.buffer(for: adoptedID))
            }
        }
        if forge.registration == .pushed {
            // The run's binding died with the old connection: watch the runner's process until it exits.
            let id = record.id
            spawnLifecycleTask(id: id) { [weak self] in
                guard let self else { return }
                defer {
                    self.guestLogs.remove(id)
                    self.finishLifecycle(id: id)
                }
                do { try await self.awaitOrphanedPushedRunner(id: id, forge: forge) } catch {}
            }
            return
        }
        guard watchesRunnerExit(of: record.id, on: forge) else {
            // A classic persistent runner is not tracked after registration, so nothing would ever move a busy
            // phase back. Scale-down confirms idleness against the forge before it removes one, so `ready` is safe.
            updateRecord(record.id) { $0.phase = .ready }
            return
        }
        let id = record.id
        Log.info(id, "resuming exit watch for \(record.phase.rawValue) instance")
        spawnLifecycleTask(id: id) { [weak self] in
            guard let self else { return }
            defer {
                self.guestLogs.remove(id)
                self.finishLifecycle(id: id)
            }
            do {
                try await self.awaitRunnerExit(id: id, forge: forge)
            } catch {
                if error is CancellationError || Task.isCancelled { return }
                Log.error(id, "exit watch failed: \(error.localizedDescription)")
            }
        }
    }

    /// Whether a registered runner on `forge` is watched until it exits: ephemeral runners (as `strict` instances' are)
    /// and JIT runners (scale sets and Relay runs) are; a classic persistent runner is not tracked after registration.
    func watchesRunnerExit(of id: String, on forge: Forge) -> Bool {
        if isEphemeral(id) { return true }
        return forge.registration.carriesJITConfig
    }

    /// Start `body` as the lifecycle task for `id` (no-op when one is already
    /// running). Check, create and insert happen under one lock: a concurrent
    /// spawn cannot start a second task, and the task's own finishLifecycle
    /// cannot run before the entry exists (which would leave a stale entry).
    func spawnLifecycleTask(id: String, body: @escaping @Sendable () async -> Void) {
        lifecycleTasks.withLock { tasks in
            guard tasks[id] == nil else { return }
            tasks[id] = Task {
                await Self.$currentLifecycleID.withValue(id) { await body() }
            }
        }
    }

    func updateRecord(_ id: String, mutate: (inout VMRecord) -> Void) {
        // A record deleted concurrently (manual delete, scale-down, engine
        // stop) is never resurrected from a racing lifecycle task, and a
        // mutation that changes nothing (the exit watch re-asserting the
        // current phase every second) costs no write.
        store.update(id: id, mutate)
    }

    func finishLifecycle(id: String) {
        lifecycleTasks.withLock { $0[id] = nil }
    }

    /// Runs one instance's lifecycle inside its trace and log context. The trace is the job's
    /// root span (spawn to teardown); with telemetry off it is a no-op span.
    func runLifecycle(id: String, claimed: Bool = false) async {
        // A warm instance keeps its trace from the pooled boot until a job claims it: one trace per instance.
        let trace = jobTrace(for: id) ?? makeJobTrace(id: id)
        jobTraces.withLock { $0[id] = trace }
        await Log.$context.withValue(trace.logContext) { await runLifecycleBody(id: id, claimed: claimed) }
        // A lifecycle that returned while the instance lives on (warm, or watching a classic runner)
        // keeps its trace for the rest of the story; failures and cancellations end it here.
        // A delete that owns the instance ends its trace after the teardown and the job's verdict; ending it here
        // would export the trace before the teardown span and with a generic result.
        let phase = store.all.first { $0.id == id }?.phase
        let deleteOwnsTrace = deletes.withLock { $0.inFlight.contains(id) || $0.tasks[id] != nil }
        if phase == nil || phase == .failed || (phase == .deleting && !deleteOwnsTrace) {
            endJobTrace(
                id: id, result: phase == .failed ? "failed" : "deleted",
                error: phase == .failed ? "lifecycle failed" : nil)
        }
    }

    func runLifecycleBody(id: String, claimed: Bool = false) async {
        defer { finishLifecycle(id: id) }
        do {
            // Resolve this record's runtime and pool (mixed fleets: per-record).
            var probe = VMRecord(id: id, phase: .cloning)
            let stored = store.all.first { $0.id == id }
            probe.runtime = stored?.runtime
            probe.image = stored?.image
            probe.pool = stored?.pool
            let recordRuntime = runtime(for: probe)
            // Never register (or boot) an instance built with less isolation than its jobs need.
            if let stored, !satisfiesIsolation(stored, account: stored.platform) {
                await deleteVMRecord(id: id, reason: "isolation: built with less than its jobs need")
                return
            }
            let ip: String?
            if claimed {
                // A claimed warm instance is booted and pinned; only registration is left.
                ip = stored?.ip
            } else {
                // A freshly spawned instance waits its turn so a burst of clones does not stampede the
                // disk; a re-entered one (recovery) is already on the host and starts at once.
                if stored?.phase == .cloning { try await spawnPacer.admit() }
                // Phase: provisioning (clone+boot for VMs, container run for
                // containers; idempotent for an existing id — recovery path).
                updateRecord(id) { $0.phase = .cloning }
                try await restampRecoveredVM(id: id)
                // A Relay instance takes its run now: the run's repo and the machine's settings decide its network
                // and caches before it boots.
                try await planRelayRun(id: id, runtime: probe.runtimeID)
                try await timed(.provision, id: id) {
                    try await recordRuntime.provision(id: id, route: route(forRecord: id))
                }
                try Task.checkCancellation()

                // Phase: booting. Runtimes return the address their registration
                // transport dials (Tart: the VM's IP for SSH); exec transports
                // (containers) return nil and register without one.
                updateRecord(id) { $0.phase = .booting }
                let bootedIP: String? = try await timed(.bootReady, id: id) {
                    try await recordRuntime.awaitReady(id: id, timeout: TimeInterval(config.vmBootTimeout))
                }
                // After every awaited runtime/forge call: a detached engine's
                // straggler must exit here, never write to the store.
                try Task.checkCancellation()
                updateRecord(id) { $0.ip = bootedIP }
                if let bootedIP {
                    Log.info(id, "booted at \(bootedIP)")
                } else {
                    Log.info(id, "instance ready (exec transport)")
                }
                // A pool instance stops here, booted and waiting to be claimed.
                if store.all.first(where: { $0.id == id })?.pooled == true {
                    updateRecord(id) { $0.phase = .warm }
                    Log.info(id, "warm")
                    return
                }
                ip = bootedIP
            }

            // Phase: registering — platform- and runtime-specific bootstrap.
            // The platform was assigned at spawn (token-gated: forges only
            // exist when their credential exists), defaulting to GitHub for
            // adopted VMs. The runtime produces the right script flavor
            // (macOS VM scripts vs Linux container scripts) for its id.
            updateRecord(id) { $0.phase = .registering }
            let account = store.all.first { $0.id == id }?.platform ?? ForgeID.github.rawValue
            guard let forge = forgeState.withLock({ $0.byPlatform[account] }) else {
                throw EngineError.registrationFailed(
                    vm: id, stderr: "no \(account) forge attached (missing token?)")
            }
            try requireHostScope(id: id, runtime: recordRuntime.id, forge: forge)
            let runnerCount = runnerCount(of: id)
            let result: ShellResult
            // A forge with one-job credentials picks the job first; this waits, idle, until there is one.
            let labels = poolLabels(for: probe)
            let acquisition = try await acquireJobIfNeeded(id: id, forge: forge, labels: labels)
            // Registration: the runtime produces the script flavor for the
            // forge and executes it through its own transport (SSH for VMs,
            // exec for containers) — the engine is transport-agnostic.
            let isScaleSet = if case .jitConfig = forge.registration { true } else { false }
            let token: String
            var runnerTokens: [String: String] = [:]
            switch forge.registration {
            case .sharedShortLived:
                // Registration tokens expire hourly; each account has its own cache.
                guard !isScaleSet else {
                    throw EngineError.registrationFailed(vm: id, stderr: "scale-set forge requires JIT registration")
                }
                token = try await registrationCache(for: account).token(fetchExpiring: {
                    try await forge.mintRegistrationTokenExpiring()
                })
            case .sharedLongLived:
                // Long-lived (Gitea family): captured at forge construction.
                guard !isScaleSet else {
                    throw EngineError.registrationFailed(vm: id, stderr: "scale-set forge requires JIT registration")
                }
                if let acquisition {
                    token = acquisition.token
                } else {
                    token = try await forge.mintRegistrationToken()
                }
            case .perRunner:
                // Each runner is created on the forge now, with its own token.
                guard !isScaleSet else {
                    throw EngineError.registrationFailed(vm: id, stderr: "scale-set forge requires JIT registration")
                }
                token = ""
                runnerTokens = try await forge.registrationTokens(
                    runnerNames: Self.runnerNames(for: id, count: runnerCount), labels: labels ?? [])
            case .jitConfig:
                guard isScaleSet else {
                    throw EngineError.registrationFailed(vm: id, stderr: "JIT registration requires a scale-set forge")
                }
                // GitHub Runner Scale Set runners authenticate with a JIT config
                // generated per runner by the scale-set message API. The engine
                // asks the forge for one config per named runner and passes each
                // encoded config to the in-VM bootstrap.
                token = ""
                runnerTokens = try await forge.jitRunnerTokens(
                    names: Self.runnerNames(for: id, count: runnerCount), labels: labels ?? [])
                guard runnerTokens.count == runnerCount else {
                    throw EngineError.registrationFailed(vm: id, stderr: "forge returned incomplete JIT configs")
                }
            case .pushed:
                // The JIT config came with the demand (Kinhin Relay): take the run this instance was spawned for.
                token = ""
                runnerTokens = try await claimPushedRun(id: id, forge: forge, runtime: probe.runtimeID)
            }
            // Registration material can surface in a failed script's output or a
            // forge error body; most of it has no prefix the redaction rules know.
            for secret in [token] + runnerTokens.values { LogRedactor.registerRegistrationSecret(secret) }
            // Not a secret: the job the acquisition token is for, which the agent is told to take.
            if let acquisition { runnerTokens[id] = acquisition.jobID }
            try Task.checkCancellation()
            let registrationRoute = route(forRecord: id)
            updateRecord(id) { stampRunnerSettings(&$0, route: registrationRoute) }
            result = try await register(
                id: id, ip: ip, on: recordRuntime, forge: forge, route: registrationRoute,
                with: RegistrationMaterial(
                    token: token, runnerTokens: runnerTokens, runnerCount: runnerCount, labels: labels))
            try Task.checkCancellation()
            // A script that failed for another reason says nothing about the server.
            if result.succeeded || result.stderr.contains(RunnerBootstrap.oneJobRefusedNote) {
                noteOneJobEnforcement(id, forge: forge, stderr: result.stderr)
            }
            guard result.succeeded else {
                // Some bootstrap tools (the runner's config.sh) report errors on stdout.
                let detail = result.stderr.isEmpty ? result.stdout : result.stderr
                throw EngineError.registrationFailed(vm: id, stderr: "exit \(result.exitCode): \(detail)")
            }
            // A multi-runner script succeeds while any slot registered; say why the others did not.
            if result.stderr.contains(RunnerBootstrap.skippedSlotNote) { Log.warn(id, result.stderr) }
            Log.info(id, "registration script finished")

            // Phase: ready (or straight to busy if it picked up a job immediately)
            updateRecord(id) { $0.phase = .ready }
            // A pushed runner was started for one job: it is busy from now on.
            if forge.registration == .pushed { await notePushedRunnerStarted(id: id, forge: forge) }

            // Stream the runners' live step output while jobs run: the forge publishes a job's log only once it is
            // done. Best effort: a runtime without it just shows the forge's log. The stream tells the runners of a
            // VM apart (several per VM) and the successive jobs of one (non-ephemeral), so it runs in every mode,
            // for as long as the instance lives (`deleteVMRecord` and the ephemeral exit below stop it).
            guestLogs.startTail(for: id) {
                Task { await recordRuntime.streamStepLogs(id, ip: ip, into: guestLogs.buffer(for: id)) }
            }

            // Scale-set runners are always one-job ephemeral, independent of
            // the fleet-wide classic-runner setting.
            if isEphemeral(id) || forge.registration.carriesJITConfig {
                defer { guestLogs.remove(id) }
                // The watch clears the spawn backoff once the runner is seen online.
                try await awaitRunnerExit(id: id, forge: forge)
            } else {
                // Nothing watches a classic runner: the script finishing is all the signal there is. Its output
                // keeps streaming until the VM is deleted.
                noteSpawnSuccess(id)
            }
        } catch is CancellationError {
            // Cancellation always originates from a path that owns teardown
            // (deleteVMRecord, scale-down, engine stop). Deleting here too
            // double-frees the VM and can resurrect the record mid-teardown.
            Log.info(id, "lifecycle cancelled")
        } catch  where Task.isCancelled {
            // Cancelled mid-call surfaces as the callee's own error (e.g.
            // URLError.cancelled from the runner list). Marking the record
            // failed would make a replacement engine delete a busy VM.
            Log.info(id, "lifecycle cancelled (\(error.localizedDescription))")
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            Log.error(id, "lifecycle failed: \(message)")
            await notePushedRunnerEnded(
                id: id, succeeded: false, message: "The instance could not start the runner: \(message)")
            recordLifecycleFailure(id: id, error: error)
            updateRecord(id) {
                $0.phase = .failed
                $0.error = message
            }
        }
    }

    /// Watch an ephemeral instance's runner(s) until their job is done, then
    /// delete it. With `runners_per_vm > 1` the instance hosts several runners
    /// named `\(id)-r1…rN`; each is tracked individually, and the instance is
    /// deleted only once EVERY runner was seen registered and then either:
    ///
    /// - `.deregisters` (GitHub, GitLab): none remain on the forge — partial
    ///   deregistration (one runner's job finished) keeps it alive for the
    ///   others;
    /// - `.idleGrace` (Gitea family): gitea-runner daemons do NOT deregister
    ///   after a job, so "busy → idle for all runners" for a short grace
    ///   period (in case the next task is already dispatching) is the signal.
    ///
    /// A `strict` Gitea/Forgejo runner is registered ephemeral, and the server removes it when its job ends: then
    /// "registered and no longer listed" also finishes it.
    ///
    /// Runners that never register trip the registration timeout. A failed
    /// runner list is retried: an API hiccup must never read as "runners
    /// deregistered", which would delete an instance mid-job.
    func awaitRunnerExit(id: String, forge: Forge) async throws {
        let allRunners = Self.runnerNames(for: id, count: runnerCount(of: id))
        // The slots this instance still answers for: one that misses the registration deadline is dropped, and one
        // that comes online late is taken back. Every decision below reads this, so a failed slot can neither tear
        // the instance down nor hold it open.
        var expected = allRunners
        let forgeName = forge.name
        let idleGrace: TimeInterval? = forge.exitSemantics == .idleGrace ? watchdog.idleGrace.timeInterval : nil
        let isScaleSetForge = if case .jitConfig = forge.registration { true } else { false }
        let deadline = Date().addingTimeInterval(TimeInterval(max(config.vmBootTimeout, 3600 * 6)))
        // Allowance for the agents inside the instance to finish registering.
        let registrationDeadline = Date().addingTimeInterval(
            max(TimeInterval(config.vmBootTimeout), watchdog.registrationGrace.timeInterval))
        var seen: Set<String> = []
        // Runners any poll (or fresh read) listed, online or not: a short job can come and go without a poll catching it
        // online, and its user still has to be removed while siblings work.
        var wasListed: Set<String> = []
        // A whole job can also fit between two polls, or run while no daemon was watching (this set is in memory). Every
        // runner of the guest registers before the first one starts, so past this grace one that is still not listed
        // beside a sibling has finished, or failed to register and has nothing running: its user goes either way.
        let unlistedDeadline = Date().addingTimeInterval(watchdog.unlistedGrace.timeInterval)
        // Slots a fresh read showed busy, online or not: a busy slot is serving a job, so it stays in `expected` even
        // after the deadline dropped it and it never showed online.
        var serving: Set<String> = []
        // The partial-registration counter and warning are per watch: one instance reports its dropped slots once.
        var reportedPartialRegistration = false
        // Runners that were ever listed, online or not. A runner that appeared
        // and then vanished completed its lifecycle even when no poll caught it
        // online (a short job finishes between two reads of the shared list).
        var appeared: Set<String> = []
        // A one-job runner's registration succeeded, so it was listed; its whole job can fit between two polls.
        let oneJob = isOneJobRunner(id, on: forge)
        if oneJob { appeared.formUnion(allRunners) }
        // Runners the forge's event stream says ran a job and finished it: a short job can start
        // and end between two list reads, so this is the only sign some runners leave.
        var reportedFinished: Set<String> = []
        var finishedLookup = FinishedLookupPace(
            interval: exitWatchInterval, isCostly: forge.finishedLookupCostsRequests, now: .now)
        // Several `strict` runners in one guest: a finished runner's user is removed while the others work.
        let sharesStrictGuest = sharesStrictGuest(id)
        var reaped: Set<String> = []
        var reapFailures: [String: Int] = [:]
        var idleSince: Date?
        // When this watch first held a finished instance for its replacement.
        var retiringSince: Date?
        // The runtime is asked less often than the forge: a dead instance
        // otherwise waits out the deadline below (hours) with its record.
        var lastLivenessCheck = ContinuousClock.now
        var deadChecks = 0
        var reportedOnline = false
        // Its job waits in the guest until this watch has closed the runner.
        var holding = heldJobForge(id, on: forge)
        // The watch reads the shared (up to a few seconds old) runner list, but
        // never deletes on it: each decision below is confirmed against the
        // forge itself, so a stale "gone" or "idle" cannot kill a busy instance.
        func confirmedRunners() async throws -> [ForgeRunner]? {
            do {
                return try await observedRunners(of: forge, expected: allRunners, fresh: true)
            } catch let error where !(error is CancellationError) && !Task.isCancelled {
                Log.warn(id, "\(forgeName) runner list failed; retrying: \(error.localizedDescription)")
                return nil
            }
        }
        // A slot dropped at the registration deadline that comes online on a fresh read is taken back before any
        // guard reads `expected`, so a busy late runner keeps its instance alive.
        @discardableResult
        func admitOnline(_ runners: [ForgeRunner]) -> Bool {
            // A slot a fresh read restores counts as listed, so when its job ends and it disappears it is finished, not failed.
            for runner in runners {
                appeared.insert(runner.name)
                wasListed.insert(runner.name)
            }
            for runner in runners where runner.online { seen.insert(runner.name) }
            for runner in runners where runner.busy { serving.insert(runner.name) }
            let before = expected.count
            expected = allRunners.filter { expected.contains($0) || seen.contains($0) || serving.contains($0) }
            // A slot taken back starts its own idle grace; the instance's idle timer must not count it as idle already.
            if expected.count != before { idleSince = nil }
            return expected.count != before
        }
        var lastPushedProbe: ContinuousClock.Instant?
        while Date() < deadline {
            try Task.checkCancellation()
            // A pushed runner can't be listed by any forge: its process inside the instance says when it is done.
            if forge.registration == .pushed,
                lastPushedProbe.map({ ContinuousClock.now - $0 >= Self.pushedProbeInterval }) ?? true
            {
                lastPushedProbe = ContinuousClock.now
                await probePushedRunner(id: id, forge: forge)
            }
            let mine: [ForgeRunner]
            do {
                mine = try await observedRunners(of: forge, expected: allRunners, fresh: false)
            } catch let error where !(error is CancellationError) && !Task.isCancelled {
                Log.warn(id, "\(forgeName) runner list failed; retrying: \(error.localizedDescription)")
                try await Task.sleep(for: exitWatchInterval)
                continue
            }
            // A detached engine's watcher must not delete or re-phase the instance.
            try Task.checkCancellation()
            for runner in mine where runner.online { seen.insert(runner.name) }
            for runner in mine {
                appeared.insert(runner.name)
                wasListed.insert(runner.name)
            }
            let expectedBefore = expected.count
            expected = allRunners.filter { expected.contains($0) || seen.contains($0) || serving.contains($0) }
            if expected.count != expectedBefore { idleSince = nil }
            let live = mine.filter { expected.contains($0.name) }
            if sharesStrictGuest, !live.isEmpty {
                let registered = Date() >= unlistedDeadline ? Set(allRunners) : wasListed
                let finished = Self.finishedRunnerCandidates(
                    expected: expected, wasListed: registered, reaped: reaped, listed: live)
                if !finished.isEmpty {
                    // Removing a user kills whatever it runs: never on the shared few-second list.
                    guard let confirmed = try await confirmedRunners() else {
                        try await Task.sleep(for: exitWatchInterval)
                        continue
                    }
                    let confirmedFinished = Self.finishedRunnerCandidates(
                        expected: finished, wasListed: registered, reaped: reaped, listed: confirmed)
                    for name in confirmedFinished {
                        if try await reapRunnerUser(id: id, runner: name, in: allRunners) {
                            reaped.insert(name)
                            expected.removeAll { $0 == name }
                            serving.remove(name)
                            Log.info(id, "removed the user of finished runner \(name)")
                            continue
                        }
                        try Task.checkCancellation()
                        reapFailures[name, default: 0] += 1
                        if reapFailures[name, default: 0] >= 3 {
                            Log.error(id, "the user of \(name) cannot be removed; deleting the VM")
                            countError(.instanceLost, component: .lifecycle)
                            await deleteVMRecord(id: id, reason: "a finished runner's user could not be removed")
                            return
                        }
                    }
                }
            }
            if idleGrace == nil, !expected.allSatisfy({ appeared.contains($0) }),
                finishedLookup.isDue(at: .now, isLastChance: Date() > registrationDeadline)
            {
                let finished = await forge.runnersReportedFinished(expected)
                reportedFinished.formUnion(finished)
                appeared.formUnion(finished)
                if !finished.isEmpty, !reportedOnline {
                    reportedOnline = true
                    noteSpawnSuccess(id)
                }
            }
            // A runner that came online proves the start worked; a script that
            // merely exited 0 does not (the agent can die right after).
            if !reportedOnline, !seen.isEmpty {
                reportedOnline = true
                noteSpawnSuccess(id)
            }
            let allSeen = expected.allSatisfy { seen.contains($0) }
            // Deregistering forges: a listed-then-gone runner is a finished
            // one. Idle-grace forges never remove their runners, so for them
            // only a runner seen online can have finished.
            let allFinished =
                allSeen || ((idleGrace == nil || oneJob) && expected.allSatisfy { appeared.contains($0) })

            if allFinished, live.isEmpty {
                guard let confirmed = try await confirmedRunners() else {
                    try await Task.sleep(for: exitWatchInterval)
                    continue
                }
                admitOnline(confirmed)
                guard !confirmed.contains(where: { expected.contains($0.name) }) else {
                    try await Task.sleep(for: exitWatchInterval)
                    continue
                }
                // Every runner completed its lifecycle; none remain. A one-job runner may never have been seen online.
                if oneJob, !reportedOnline { noteSpawnSuccess(id) }
                // A runner the engine retired may have run a job no poll saw it busy with.
                reportedFinished.formUnion(await forge.runnersReportedFinished(expected))
                let phase = store.all.first { $0.id == id }?.phase
                if phase == .busy || idleGrace != nil || !reportedFinished.isEmpty {
                    Log.info(id, "all jobs finished; \(forgeName) runners deregistered; deleting VM")
                    await deleteVMRecord(id: id, reason: "jobs finished")
                } else {
                    if isScaleSetForge {
                        // A scale-set runner is ephemeral and only disappears early when GitHub
                        // removed it: the job it was reserved for was cancelled before pickup.
                        Log.info(id, "runner removed on GitHub before taking a job (cancelled?); deleting VM")
                        await deleteVMRecord(id: id, reason: "cancelled remotely")
                    } else {
                        Log.warn(id, "runners vanished while ready; deleting VM")
                        await deleteVMRecord(id: id, reason: "runners vanished")
                    }
                }
                return
            }
            if !live.isEmpty {
                if live.contains(where: \.busy) {
                    idleSince = nil
                    if let held = holding {
                        switch try await releaseHeldJob(id: id, forge: held) {
                        case .released: holding = nil
                        case .waiting: break
                        case .unsafe(let reason):
                            Log.error(id, "\(reason); deleting the instance")
                            countError(.instanceLost, component: .lifecycle)
                            await deleteVMRecord(id: id, reason: reason)
                            return
                        }
                    }
                    updateRecord(id) { $0.phase = .busy }
                    noteJobPickedUp(id: id)
                } else {
                    updateRecord(id) { $0.phase = .ready }
                    if let idleGrace, allSeen {
                        let since = idleSince ?? Date()
                        idleSince = since
                        if Date().timeIntervalSince(since) >= idleGrace {
                            guard let confirmed = try await confirmedRunners() else {
                                idleSince = nil
                                try await Task.sleep(for: exitWatchInterval)
                                continue
                            }
                            // A slot taken back here starts its own grace: nothing is deleted on this read.
                            if admitOnline(confirmed) {
                                try await Task.sleep(for: exitWatchInterval)
                                continue
                            }
                            guard !confirmed.contains(where: { $0.busy && expected.contains($0.name) }) else {
                                idleSince = nil
                                try await Task.sleep(for: exitWatchInterval)
                                continue
                            }
                            switch try await idleVerdict(of: id, forge: forge) {
                            case .keep:
                                idleSince = nil
                                try await Task.sleep(for: exitWatchInterval)
                                continue
                            case .surplus:
                                await deleteVMRecord(id: id, reason: "scale down: idle and never used")
                            case .finished(let outcome):
                                let since = retiringSince ?? Date()
                                retiringSince = since
                                if try await awaitsReplacement(id, forge: forge, since: since) {
                                    try await Task.sleep(for: exitWatchInterval)
                                    continue
                                }
                                Log.info(
                                    id, "\(forgeName) runners idle \(Int(idleGrace))s; job complete; deleting VM")
                                await deleteVMRecord(id: id, reason: "jobs finished", outcome: outcome)
                            }
                            return
                        }
                    }
                }
            }
            // A slot still missing past the registration deadline decides the instance's fate: it is deleted when
            // none of its runners came up, and given up on while the others serve (below).
            if !allSeen, Date() > registrationDeadline {
                guard let confirmed = try await confirmedRunners() else {
                    try await Task.sleep(for: exitWatchInterval)
                    continue
                }
                admitOnline(confirmed)
                guard !expected.allSatisfy({ seen.contains($0) }) else { continue }
                // A slot that never came online is the failed one: gone from the list it finished instead, and an
                // idle-grace forge keeps its records, so there a listed but offline slot counts too.
                // Judged on the fresh read: a slot listed offline in the cached poll may already be gone.
                let listed = Set(confirmed.map(\.name))
                // A slot confirmed busy is serving a job even when it never showed online: it is not missing.
                let busyNames = Set(confirmed.filter(\.busy).map(\.name))
                let missing = expected.filter {
                    !seen.contains($0) && !busyNames.contains($0)
                        && ((idleGrace != nil && !oneJob) || !appeared.contains($0) || listed.contains($0))
                }
                // With nothing missing, every unseen slot finished: there is no failed registration to act on, so the
                // VM stays and the liveness check below still runs.
                if !missing.isEmpty {
                    // A slot that fails to register on its own must not cost the slots that did: while one runner of
                    // the instance is up, keep it and stop answering for the slots that never came online.
                    // A busy runner in heartbeat loss is still serving its job: only neither online nor busy is dead.
                    if confirmed.contains(where: { ($0.online || $0.busy) && expected.contains($0.name) }) {
                        expected.removeAll { missing.contains($0) }
                        // A dropped slot stays out of `serving` until a later fresh read shows it busy again.
                        serving.subtract(missing)
                        // Telemetry only: the instance is serving its other slots, so the spawn backoff stays clear,
                        // but a half-registered VM must not be invisible next to a torn-down one.
                        if !reportedPartialRegistration {
                            reportedPartialRegistration = true
                            countError(.runnerNotRegistered, component: .lifecycle)
                            Log.warn(
                                id,
                                "\(missing.count) of \(allRunners.count) runners did not register on \(forgeName); keeping the VM for the remaining \(expected.count)"
                            )
                        }
                        continue
                    }
                    Log.warn(id, "runners never registered on \(forgeName); deleting VM")
                    // Counted here: the delete below removes the record before the
                    // reconcile pass could see it `.failed` and note the failure.
                    noteSpawnFailure(
                        runtime: recordedRuntime(of: id), reason: "runner did not register within timeout")
                    countError(.runnerNotRegistered, component: .lifecycle)
                    await deleteVMRecord(id: id, reason: "registration timeout")
                    return
                }
            }
            if ContinuousClock.now - lastLivenessCheck >= watchdog.livenessInterval {
                lastLivenessCheck = ContinuousClock.now
                switch await liveness(of: id) {
                case .alive: deadChecks = 0
                case .unknown: break
                case .dead(let state):
                    deadChecks += 1
                    if deadChecks >= watchdog.livenessMisses {
                        let phase = store.all.first { $0.id == id }?.phase.rawValue ?? "unknown"
                        Log.error(
                            id,
                            "instance is \(state == .gone ? "gone" : "stopped") while its runner was \(phase); cleaning up"
                        )
                        countError(.instanceLost, component: .lifecycle)
                        await deleteVMRecord(id: id, reason: "instance \(state == .gone ? "gone" : "stopped")")
                        return
                    }
                }
            }
            try await Task.sleep(for: exitWatchInterval)
        }
        Log.warn(id, "ephemeral watch timed out; deleting VM")
        await deleteVMRecord(id: id, reason: "timeout")
    }

    /// The expected runners as the forge shows them. A server with no runner
    /// list (Forgejo through v14) cannot say which runner runs what, so each
    /// expected runner is reported registered (its registration script
    /// succeeded before the watch began) and busy exactly while any task of
    /// the scope is running. That keeps the rule safe: an instance is only
    /// ever judged idle when nothing at all is running in the scope, and a
    /// runner that never got a job is reclaimed the same way, once the scope
    /// goes quiet. `fresh` asks the forge itself (before acting on idleness).
    func observedRunners(of forge: Forge, expected: [String], fresh: Bool) async throws -> [ForgeRunner] {
        let all =
            fresh
            ? try await runnerDirectory.freshRunners(of: forge)
            : try await runnerDirectory.runners(of: forge)
        // Asked after the list: that call is what discovers the list is absent.
        if let running = try await forge.unlistedRunnerActivity(fresh: fresh) {
            return expected.map { ForgeRunner(id: $0, name: $0, busy: running > 0) }
        }
        let mine = all.filter { expected.contains($0.name) }
        guard isStrictSingleRunner(expected) else { return mine }
        let retired = await forge.retireSingleJobRunners(mine)
        return mine.filter { !retired.contains($0.id) }
    }

    /// Whether `id`'s runners were registered to take one job: a `strict` guest on a forge that removes them after it.
    func isOneJobRunner(_ id: String, on forge: Forge) -> Bool {
        guard forge.removesOneJobRunners, let record = store.all.first(where: { $0.id == id }) else { return false }
        return record.runtimeID != .host && Self.builtMode(record) == .strict
    }

    /// Refuses the server from now on, and records it for `kinhin doctor`, when it did not limit a `strict` runner to
    /// one job (the script has then started no runner).
    func noteOneJobEnforcement(_ id: String, forge: Forge, stderr: String) {
        guard isOneJobRunner(id, on: forge) else { return }
        let enforced = !stderr.contains(RunnerBootstrap.oneJobRefusedNote)
        if !enforced {
            forge.markRunnersNotLimitedToOneJob()
            Log.warn(id, "account '\(forge.account)': \(RunnerBootstrap.oneJobRefusedNote)")
        }
        if let oneJobDirectory {
            OneJobEnforcement.record(account: forge.account, enforced: enforced, in: oneJobDirectory)
        }
    }

    /// The runtime recorded for `id` (the default pool's when unrecorded).
    func recordedRuntime(of id: String) -> RuntimeID {
        store.all.first { $0.id == id }?.runtimeID ?? routing.defaultRuntime
    }

    /// A runner of `id` registered: its runtime's spawn backoff clears.
    func noteSpawnSuccess(_ id: String) {
        let runtime = recordedRuntime(of: id)
        spawnBackoff.withLock { $0.recordSuccess(runtime) }
    }

    /// The runner names an instance registers: the instance id itself, or
    /// `\(id)-r1…rN` when it hosts several runners.
    static func runnerNames(for id: String, count: Int) -> [String] {
        let count = max(1, count)
        return count == 1 ? [id] : (1...count).map { "\(id)-r\($0)" }
    }

    /// `outcome` is what the guest said about its job, for a forge that cannot say.
    func deleteVMRecord(id: String, reason: String, outcome: JobOutcome? = nil) async {
        guard deletes.withLock({ $0.inFlight.insert(id).inserted }) else { return }
        defer { deletes.withLock { _ = $0.inFlight.remove(id) } }
        // Taken before the first await: the instance's lifecycle ends (and drops its trace) once it sees the delete.
        let deletedTrace = jobTrace(for: id)
        Log.info(id, "deleting VM (\(reason))")
        updateRecord(id) { $0.phase = .deleting }
        // Stop the instance's lifecycle — unless that lifecycle is the caller
        // (its exit watcher deleting a finished VM): cancelling ourselves
        // would fail the runner cleanup below, silently, on cancellation.
        if Self.currentLifecycleID != id {
            let task = lifecycleTasks.withLock { $0[id] }
            task?.cancel()
        }

        // Clean up any lingering runner registrations for this VM on every
        // attached forge — the VM id itself, or its indexed runners (\(id)-rN).
        let attached = forgeState.withLock { Array($0.byPlatform.values) }
        for forge in attached {
            await bestEffortAsync(id, "cleaning up stale runner registrations") {
                let stale = try await runnerDirectory.freshRunners(of: forge).filter {
                    $0.name == id || $0.name.hasPrefix("\(id)-r")
                }
                for runner in stale {
                    await bestEffortAsync(id, "deleting runner \(runner.name)") {
                        try await forge.deleteRunner(id: runner.id)
                    }
                }
            }
        }
        // The forge is asked for the job's verdict while the instance is torn down (not before): the read can need
        // a few retries, and it must not hold the instance's resources.
        // A Relay job whose runner never reported its end fails on Relay rather than hanging there (a no-op otherwise).
        await notePushedRunnerEnded(id: id, succeeded: false, message: "The instance was removed (\(reason)).")
        let finalize: Task<Void, Never>? =
            reason == "jobs finished"
            ? Task { await noteJobFinished(id: id, trace: deletedTrace, outcome: outcome) } : nil
        // Runtime teardown (per-record: stop+delete the VM, or container rm).
        var probe = VMRecord(id: id, phase: .deleting)
        probe.runtime = store.all.first { $0.id == id }?.runtime
        do {
            try await timed(.teardown, id: id) { try await runtime(for: probe).teardown(id: id) }
        } catch is CancellationError {
            // The instance may still exist: keep the record in `.deleting` so the
            // reconcile pass (or the next start) finishes the idempotent teardown.
            Log.info(id, "teardown interrupted; will retry")
            return
        } catch {
            // Keep the record in `.deleting`: dropping it would leave an
            // untracked instance eating disk. The reconcile pass retries it.
            let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            Log.error(id, "teardown failed; will retry: \(message)")
            deletes.withLock { _ = $0.failed.insert(id) }
            updateRecord(id) { $0.error = "teardown failed: \(message)" }
            return
        }
        await finalize?.value
        endJobTrace(id: id, result: Self.traceResult(forDeleteReason: reason), error: nil)
        guestLogs.remove(id)  // a non-ephemeral runner's live output stream ends with its VM
        relayRunEnded(id: id)
        store.remove(id: id)
        instanceLedger?.release(id)
        deletes.withLock { _ = $0.failed.remove(id) }
        Log.info(id, "VM deleted")
    }

    // MARK: - Background deletes

    /// Tears `id` down in its own task and returns at once, so a reconcile pass never waits on a
    /// teardown (each can take minutes: a stop and a delete, up to 120 s each). Single-flight per
    /// instance: false when a delete of `id` is already running or scheduled. The pass sees the
    /// record's `.deleting` phase (or its removal) on a later turn; `settleDeletes` waits for them.
    /// `resolveReason`, when given, names the delete from inside the teardown task (it may wait on the forge), so the
    /// pass that schedules it never does; `reason` is the fallback it is given when there is none.
    @discardableResult
    func scheduleDelete(
        id: String, reason: String, resolveReason: (@Sendable (String) async -> String)? = nil
    ) -> Bool {
        deletes.withLock { state in
            guard state.tasks[id] == nil, !state.inFlight.contains(id), !state.reclaiming.contains(id) else {
                return false
            }
            // The task removes itself under this same lock, so it cannot finish before it is stored.
            state.tasks[id] = Task { [weak self] in
                let named = await resolveReason?(id) ?? reason
                await self?.deleteVMRecord(id: id, reason: named)
                self?.deletes.withLock { $0.tasks[id] = nil }
            }
            return true
        }
    }

    /// Waits for every scheduled delete, up to `timeout` (nil: as long as it takes).
    func settleDeletes(timeout: Duration? = nil) async {
        let tasks = deletes.withLock { Array($0.tasks.values) }
        if let timeout {
            await drain(tasks, timeout: timeout)
        } else {
            for task in tasks { await task.value }
        }
    }

    /// Instances torn down at once when the engine stops.
    static let stopDeleteConcurrency = 8
    /// How long `stop()` waits for those teardowns. The RPC handler gives a call 120 s; the stop must
    /// answer inside it. Whatever is still tearing down keeps running in the background and, if the
    /// process exits first, is finished by the next start (the record stays `.deleting`).
    static let stopDeleteBudget: Duration = .seconds(100)

    /// Engine stop: cancels every lifecycle and deletes every active instance, up to
    /// `stopDeleteConcurrency` at a time, within `stopDeleteBudget` in total.
    func deleteAllActiveVMs(budget: Duration = FleetEngine.stopDeleteBudget) async {
        let tasks = lifecycleTasks.withLock { tasks -> [Task<Void, Never>] in
            defer { tasks.removeAll() }
            return Array(tasks.values)
        }
        for task in tasks {
            task.cancel()
        }
        // Give tasks a moment to clean their VMs up. Cancellation here only
        // shortens the grace period; the sweep below still runs. Nothing to
        // wait for when no lifecycle task was running.
        if !tasks.isEmpty {
            do {
                try await Task.sleep(for: .seconds(2))
            } catch is CancellationError {
                // Stop waiting early, but still sweep below.
            } catch {
                Log.warn("engine", "stop-grace sleep failed: \(error.localizedDescription)")
            }
        }
        let remaining = store.all.filter { $0.phase.isActive }.map(\.id)
        let sweep = Task {
            do {
                _ = try await boundedMap(remaining, limit: Self.stopDeleteConcurrency) { id in
                    await self.deleteVMRecord(id: id, reason: "engine stopped")
                }
            } catch {
                Log.warn("engine", "stop sweep interrupted: \(error.localizedDescription)")
            }
        }
        let background = deletes.withLock { Array($0.tasks.values) }
        await drain([sweep] + background, timeout: budget)
    }
}
