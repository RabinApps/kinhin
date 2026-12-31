import Foundation

// FleetEngine — a Kinhin Relay run's network and caches (`RelayRunPlan`). The run is claimed before its instance is
// provisioned, so the machine's settings (read from Relay then) and the run's repo can decide how the instance boots:
// softnet for Tart VMs unless the local network is allowed, the repo's tool cache restored from a directory of the
// run's own, and, for a run that saves the cache, the repo's Docker cache volume. When the runner exits, a run that
// saves has its tool cache collected and its dockerd stopped cleanly before the job is reported over and the
// instance deleted. `RelayRepoCache` and `RelayDockerCacheVolumes` apply the size, total and expiry limits.
extension FleetEngine {
    /// Whether `account` is a forge whose runs are pushed (Kinhin Relay).
    func isPushedAccount(_ account: String?) -> Bool {
        guard let account else { return false }
        return forgeState.withLock { $0.byPlatform[account]?.registration == .pushed }
    }

    /// Claims the run instance `id` was spawned for and plans it. A no-op for every other instance and for one that
    /// already has a plan (recovery). Throws when no run waits any more, so the instance is never made.
    func planRelayRun(id: String, runtime: RuntimeID?) async throws {
        guard relayPlans.withLock({ $0[id] == nil }),
            let account = store.all.first(where: { $0.id == id })?.platform,
            let forge = forgeState.withLock({ $0.byPlatform[account] }) as? RelayForge
        else { return }
        guard let run = await forge.claimPushedRun(runnerName: id, runtime: runtime) else {
            throw EngineError.registrationFailed(vm: id, stderr: "no Kinhin Relay job is waiting for it any more")
        }
        let settings = await forge.runSettings()
        let plan = RelayRunPlan.make(
            id: id, repository: run.repository, savesCache: run.savesCache, settings: settings, cache: relayCache)
        relayPlans.withLock { $0[id] = plan }
        if let key = plan.repoKey, plan.dockerCacheGB != nil { relayCache.touchDocker(key) }
        sweepRelayCaches(limits: plan.limits, dockerCacheGB: settings.dockerCacheGb)
        if plan.softnet, runtime == .tart { Log.info(id, "the job's VM boots with softnet (no local network)") }
    }

    /// After the runner of a Relay run exited: for a successful job that saves the cache, writes its tool cache to
    /// the run's directory and keeps it as the repo's, and stops dockerd so the repo's Docker volume is consistent.
    func saveRelayCaches(id: String, record: VMRecord, runtime: any Runtime, succeeded: Bool) async {
        guard succeeded, let plan = relayPlans.withLock({ $0[id] }), plan.savesCache, let key = plan.repoKey else {
            return
        }
        if let run = plan.cacheRun {
            let guestPath: String =
                switch record.runtimeID {
                case .tart: RelayCacheMount.macOSGuestPath
                case .host: run.path
                default: RelayCacheMount.linuxGuestPath
                }
            await bestEffortAsync(id, "saving the tool cache") {
                let result = try await runtime.execRegistration(
                    id, ip: record.ip, RunnerBootstrap.relayToolCacheSaveScript(name: id, cacheDirectory: guestPath),
                    timeout: 900)
                if !result.succeeded { Log.warn(id, "the tool cache was not saved: \(result.failureExcerpt)") }
            }
            switch relayCache.collect(id: id, repoKey: key, savesCache: true, perRepoGB: plan.limits.perRepoGB) {
            case .saved(let bytes):
                Log.info(
                    id,
                    "saved the tool cache of \(key) (\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)))"
                )
            case .tooLarge(let bytes):
                Log.info(
                    id,
                    "the tool cache (\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))) is larger than the \(plan.limits.perRepoGB) GB per repo limit, so it was not kept"
                )
            case .skipped:
                break
            }
            relayCache.prune(limits: plan.limits, activeRuns: activeRelayRuns())
        }
        if plan.dockerCacheGB != nil, record.runtimeID == .appleContainer {
            await bestEffortAsync(id, "stopping dockerd before the Docker cache is kept") {
                let seconds = AppleContainerRuntime.dockerStopSeconds
                _ = try await runtime.execRegistration(
                    id, ip: record.ip, AppleContainerRuntime.dockerStopScript(seconds: seconds),
                    timeout: TimeInterval(seconds + 15))
            }
        }
    }

    /// The instance of a Relay run is gone: its plan and its cache directory go too.
    func relayRunEnded(id: String) {
        guard relayPlans.withLock({ $0.removeValue(forKey: id) }) != nil else { return }
        relayCache.finishRun(id: id)
    }

    /// Instances with a Relay plan, whose cache directories a sweep keeps.
    func activeRelayRuns() -> Set<String> { relayPlans.withLock { Set($0.keys) } }

    /// Applies the limits to the tool caches now, and to the Docker cache volumes in the background (expired repos,
    /// and volumes of a size other than `dockerCacheGB`).
    func sweepRelayCaches(limits: RelayRepoCache.Limits, dockerCacheGB: Int) {
        let expired = relayCache.prune(limits: limits, activeRuns: activeRelayRuns())
        guard let volumes = relayVolumes else { return }
        let shell = relayShell
        Task.detached {
            await RelayDockerCacheVolumes.delete(
                where: { key, sizeGB in expired.contains(key) || sizeGB != dockerCacheGB }, volumes: volumes,
                shell: shell, bin: AppleContainerRuntime.resolvedBinaryPath)
        }
    }
}
