import Foundation

// FleetEngine — the lifecycle of instances whose job was pushed with its
// registration (`ForgeRegistration.pushed`, Kinhin Relay). No forge can list
// such a runner, so its process is watched inside the instance instead: the
// runner records its exit status, a probe reads it, and the forge is told the
// job ended (with the usage sampled meanwhile) before the exit watch sees the
// runner gone and deletes the instance.
extension FleetEngine {
    /// How often a pushed runner's process is probed and its usage sampled.
    static let pushedProbeInterval: Duration = .seconds(5)

    /// The runners an instance on `forge` hosts: one for pushed runs, else `runners_per_vm`.
    func runnerCount(on forge: Forge) -> Int {
        forge.registration == .pushed ? 1 : max(1, config.runnersPerVM)
    }

    /// Claims the run an instance was spawned for: its JIT config keyed by the instance's runner name.
    func claimPushedRun(id: String, forge: Forge, runtime: RuntimeID?) async throws -> [String: String] {
        guard let pushed = forge as? any ForgeWithPushedRuns else {
            throw EngineError.registrationFailed(vm: id, stderr: "pushed registration requires a Relay forge")
        }
        guard let run = await pushed.claimPushedRun(runnerName: id, runtime: runtime) else {
            // The run went to another instance or back to the gateway: this one has nothing to do.
            throw EngineError.registrationFailed(vm: id, stderr: "no Kinhin Relay job is waiting for it any more")
        }
        return [id: run.jitConfig]
    }

    /// The runner of `id` started: the forge sends `job started`, and the instance counts as busy.
    func notePushedRunnerStarted(id: String, forge: Forge) async {
        guard let pushed = forge as? any ForgeWithPushedRuns else { return }
        let record = store.all.first { $0.id == id }
        let runtime = record?.runtimeID ?? routing.defaultRuntime
        let shape = RuntimeCapacity.shape(of: runtime, in: config)
        await pushed.pushedRunnerStarted(
            id, cpus: record?.cpus ?? shape.cpu, memoryMB: (record?.memoryGB ?? shape.memoryGB) * 1024)
        updateRecord(id) { $0.phase = .busy }
        noteJobPickedUp(id: id)
    }

    /// The runner of `id` will not run (registration failed, the instance went away): `job failed`.
    func notePushedRunnerEnded(id: String, succeeded: Bool, message: String?) async {
        let forges = forgeState.withLock { Array($0.byPlatform.values) }
        for case let pushed as any ForgeWithPushedRuns in forges {
            await pushed.pushedRunnerEnded(id, succeeded: succeeded, message: message)
        }
    }

    /// One probe of the runner of `id` on a pushed forge: a usage sample while it
    /// runs, and the forge told once it exited. Returns the state it saw (nil
    /// when the probe could not run: the next one asks again).
    @discardableResult
    func probePushedRunner(id: String, forge: Forge) async -> RunnerBootstrap.RelayRunnerState? {
        guard let pushed = forge as? any ForgeWithPushedRuns,
            let record = store.all.first(where: { $0.id == id })
        else { return nil }
        let runtime = runtime(for: record)
        let output: ShellResult
        do {
            output = try await runtime.execRegistration(
                id, ip: record.ip, RunnerBootstrap.relayRunnerProbeScript(name: id), timeout: 30)
        } catch {
            Log.warn(id, "couldn't check the Relay runner: \(error.localizedDescription)")
            return nil
        }
        guard let state = RunnerBootstrap.RelayRunnerState(probeOutput: output.stdout) else { return nil }
        switch state {
        case .running:
            if let usage = await usageSampler.snapshot(for: [record]).byInstance[id] {
                await pushed.recordPushedRunnerUsage(id, usage, perInstanceCores: record.runtimeID == .tart)
            }
        case .exited(let status):
            let succeeded = status == 0
            // Before the job is reported over: the instance is deleted once it is, and the caches live in it.
            await saveRelayCaches(id: id, record: record, runtime: runtime, succeeded: succeeded)
            await pushed.pushedRunnerEnded(
                id, succeeded: succeeded,
                message: succeeded ? nil : "The runner exited with status \(status.map(String.init) ?? "unknown").")
        case .gone:
            await pushed.pushedRunnerEnded(id, succeeded: false, message: "The runner stopped without reporting how.")
        }
        return state
    }

    /// An instance found mid-job after a restart: its run's binding died with
    /// the old connection, so it is only watched until its runner exits, then deleted.
    func awaitOrphanedPushedRunner(id: String, forge: Forge) async throws {
        while true {
            try Task.checkCancellation()
            switch await probePushedRunner(id: id, forge: forge) {
            case .exited, .gone:
                await deleteVMRecord(id: id, reason: "jobs finished")
                return
            case .running, nil:
                try await Task.sleep(for: Self.pushedProbeInterval)
            }
        }
    }
}
