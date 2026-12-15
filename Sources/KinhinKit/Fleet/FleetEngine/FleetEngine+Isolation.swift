import Foundation

// FleetEngine — which isolation an instance must have, and retiring the ones that do not have it.
//
// A forge hands a job to any registered runner whose labels match, so kinhin cannot choose which instance runs which
// job. An instance is therefore built for the strictest job it could ever be handed, not for the job that caused the
// spawn: where the config does not spell out a mode, that job's origin is unknown and the instance is `strict`.
extension FleetEngine {
    // MARK: - Requirement

    /// The mode an instance registered for `account` needs. An explicit mode wins; anything unset is `strict`. An
    /// account that covers many repositories (an org, a group, a pool) can be handed any of their jobs, so every
    /// project and route override can tighten it and none can loosen the fleet's. nil (a warm instance, or an account
    /// the config does not name) takes the strictest of all accounts.
    static func requiredMode(config: KinhinConfig, account: String?) -> IsolationMode {
        guard let account, let entry = config.accounts.first(where: { $0.name == account }) else {
            let modes = config.accounts.map { requiredMode(config: config, entry: $0) }
            return strictest(modes) ?? config.isolation ?? .strict
        }
        return requiredMode(config: config, entry: entry)
    }

    private static func requiredMode(config: KinhinConfig, entry: AccountConfig) -> IsolationMode {
        let routes = config.runtimes?.routes ?? []
        let modes: [IsolationMode]
        // A GitLab path of two or more segments may be a subgroup holding many projects, and nothing tells which, so
        // it is treated as covering many.
        if entry.isSingleRepositoryScope, entry.forge != .gitlab {
            let prefix = entry.scope.lowercased() + "@"
            modes =
                [config.repositoryIsolation(repository: entry.scope) ?? entry.isolation ?? config.isolation ?? .strict]
                + routes.filter { $0.pattern.lowercased().hasPrefix(prefix) }.compactMap(\.isolation)
        } else {
            modes =
                [entry.isolation ?? config.isolation ?? .strict] + config.projects.compactMap(\.isolation)
                + routes.compactMap(\.isolation)
        }
        return strictest(modes) ?? .strict
    }

    private static func strictness(_ mode: IsolationMode) -> Int {
        switch mode {
        case .strict: return 2
        case .shared: return 1
        case .off: return 0
        }
    }

    private static func strictest(_ modes: [IsolationMode]) -> IsolationMode? {
        modes.max { strictness($0) < strictness($1) }
    }

    // MARK: - Instances

    /// The mode `record`'s instance was built with. A record from before the stamp was built as `shared`; one this
    /// build cannot read counts as unisolated.
    static func builtMode(_ record: VMRecord) -> IsolationMode {
        guard let stamp = record.isolation else { return .shared }
        return IsolationMode(rawValue: stamp) ?? .off
    }

    /// The stamp of an instance found without a record. Instances are built to their account's requirement, so it can
    /// be unisolated only where some account asks for `none`; otherwise it counts as an unstamped (`shared`) one.
    static func adoptedStamp(config: KinhinConfig) -> String? {
        let canBuildUnisolated = config.accounts.contains { requiredMode(config: config, account: $0.name) == .off }
        return canBuildUnisolated ? IsolationMode.off.rawValue : nil
    }

    /// Whether `record`'s instance may serve `account`. Host runners are left to `HostSandboxMode`, except that no
    /// runner serves an account whose forge `strict` refuses.
    func satisfiesIsolation(_ record: VMRecord, account: String?) -> Bool {
        if strictForgeRefusal(account: account) != nil { return false }
        if record.runtimeID == .host { return true }
        let required = Self.requiredMode(config: config, account: account)
        guard Self.strictness(Self.builtMode(record)) >= Self.strictness(required) else { return false }
        // Built when `strict_runners_per_vm` allowed more runners than it does now (or a forge that cannot share).
        if Self.builtMode(record) == .strict, (record.runtimeID ?? .tart) == .tart,
            (record.runners ?? 1) > config.strictRunnersPerVMInForce
        {
            return false
        }
        // Built from a pool `strict` now refuses (by an earlier kinhin, say): no new job goes to it.
        let runtime = record.runtimeID ?? .tart
        guard strictRefusal(runtime: runtime, pool: record.pool, account: account) == nil else { return false }
        return meetsSettings(record)
    }

    /// Whether `record`'s instance has what `tart_softnet`, `runner_sandbox` and `runner_user_sudo: false` now ask
    /// for. A `strict` one needs none of them: it boots behind Softnet and serves one job, alone.
    private func meetsSettings(_ record: VMRecord) -> Bool {
        guard Self.builtMode(record) != .strict else { return true }
        let isTart = (record.runtimeID ?? .tart) == .tart
        // Kinhin Relay's `local-network` setting, not `tart_softnet`, picks a Relay VM's network.
        if config.tartSoftnet == true, isTart, record.softnet != true, !isPushedAccount(record.platform) {
            return false
        }
        if config.runnerSandbox == true, record.sandbox != true { return false }
        // A lone unsandboxed runner is the guest's own user, with sudo whatever the setting says.
        let shared = (record.runners ?? config.runnersPerVM) > 1
        return !shared || config.runnerUserSudo == true || record.runnerSudo == false
    }

    /// `runners_per_vm` after the cap of the strictest account: one figure for the whole scale plan.
    var effectiveRunnersPerVM: Int { Self.effectiveRunnersPerVM(config: config) }

    /// The same figure from a config alone, so `kinhin doctor` reports what `status` and the scaler enforce.
    static func effectiveRunnersPerVM(config: KinhinConfig) -> Int {
        let mode = requiredMode(config: config, account: nil)
        return IsolationPolicy.make(mode, explicit: false, strictRunnersPerVM: config.strictRunnersPerVMInForce)
            .effectiveRunnersPerVM(max(1, config.runnersPerVM))
    }

    /// Records on a new instance what it is about to be built with.
    func stampIsolation(_ record: inout VMRecord) {
        guard record.runtimeID != .host else {
            // A job acquisition token is for one job, so a `strict` Buildkite instance has one runner on the Mac too.
            if acquiresPerJob(account: record.platform) { record.runners = 1 }
            return
        }
        let mode = Self.requiredMode(config: config, account: record.platform)
        record.isolation = mode.rawValue
        // Only a Tart guest shares a `strict` guest between runners; an Apple container is already one microVM per job.
        let policy = IsolationPolicy.make(
            mode, explicit: false,
            strictRunnersPerVM: record.runtimeID == .tart ? config.strictRunnersPerVMInForce : 1)
        let isPushed = isPushedAccount(record.platform)
        // A pushed run has one job's JIT config, so its instance hosts one runner.
        record.runners = isPushed ? 1 : policy.effectiveRunnersPerVM(effectiveRunnersPerVM)
        let softnet = isPushed ? policy.requiresSoftnet : policy.effectiveSoftnet(config.tartSoftnet)
        record.softnet = record.runtimeID == .tart && softnet
        stampRunnerSettings(&record, route: RepoRoute.from(config: config, isolation: policy))
    }

    /// Records how `record`'s runners are registered. Done again at registration, which a warm instance reaches later
    /// than it is built.
    func stampRunnerSettings(_ record: inout VMRecord, route: RepoRoute) {
        record.sandbox = route.runnerSandbox
        record.runnerSudo = route.runnerUserSudo
    }

    /// How many runners the instance `id` registers: one for pushed runs, else what it was stamped with, else the
    /// configured number.
    func runnerCount(of id: String) -> Int {
        let record = store.all.first { $0.id == id }
        if isPushedAccount(record?.platform) { return 1 }
        return max(1, record?.runners ?? config.runnersPerVM)
    }

    /// The policy `record`'s instance is provisioned and registered with. The origin is always unknown: the jobs it
    /// will be handed are not known when it is built, so its cache layer is never one a promotion could vouch for.
    static func policy(of record: VMRecord) -> IsolationPolicy {
        guard record.isolation != nil else {
            return record.softnet == true ? .standard.requiringSoftnet() : .standard
        }
        let policy = IsolationPolicy.make(builtMode(record), explicit: false, origin: .unknown)
        return record.softnet == true ? policy.requiringSoftnet() : policy
    }

    /// A `strict` instance serves one job whatever `vm.ephemeral` says.
    func isEphemeral(_ id: String) -> Bool {
        if config.vm.ephemeral { return true }
        return store.all.first { $0.id == id }.map { Self.builtMode($0) == .strict } ?? false
    }

    /// Whether `names` are the runners of a `strict` instance: one runner, one job.
    func isStrictSingleRunner(_ names: [String]) -> Bool {
        guard names.count == 1, let record = store.all.first(where: { $0.id == names[0] }) else { return false }
        return record.runtimeID != .host && Self.builtMode(record) == .strict
    }

    // MARK: - Retiring

    /// Deletes instances built with less isolation than their account now needs (recovered ones, or after a config
    /// edit). A busy one is left to finish its job; a registered one goes only once the forge confirms it is idle.
    /// A held recovered instance is not touched: nothing is known about its runner yet.
    func retireUnfitInstances() async {
        let held = Set(pendingAdoptions.withLock { Array($0.keys) })
        for record in store.all where !held.contains(record.id) {
            switch record.phase {
            case .busy, .deleting, .failed: continue
            case .cloning, .booting, .warm, .registering, .ready: break
            }
            guard !satisfiesIsolation(record, account: record.platform) else { continue }
            if record.phase == .ready {
                guard await confirmIdleForScaleDown(record.id) else { continue }
            }
            scheduleDelete(id: record.id, reason: "isolation: built with less than its jobs need")
        }
    }
}

// MARK: - Config

extension KinhinConfig {
    /// The mode each account's runner instances are built with, by the engine's own rule: what the doctor and the app
    /// say about runners. With no account, the fleet's mode.
    public var runnerIsolationModes: [IsolationMode] {
        guard !accounts.isEmpty else { return [FleetEngine.requiredMode(config: self, account: nil)] }
        return accounts.map { FleetEngine.requiredMode(config: self, account: $0.name) }
    }
}
