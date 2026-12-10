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
        if entry.isSingleRepositoryScope {
            let prefix = entry.scope.lowercased() + "@"
            modes =
                [config.configuredIsolation(repository: entry.scope) ?? .strict]
                + routes.filter { $0.pattern.lowercased().hasPrefix(prefix) }.compactMap(\.isolation)
        } else {
            modes =
                [config.isolation ?? .strict] + config.projects.compactMap(\.isolation) + routes.compactMap(\.isolation)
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

    /// Whether `record`'s instance may serve `account`. Host runners are left to `HostSandboxMode`.
    func satisfiesIsolation(_ record: VMRecord, account: String?) -> Bool {
        if record.runtimeID == .host { return true }
        let required = Self.requiredMode(config: config, account: account)
        return Self.strictness(Self.builtMode(record)) >= Self.strictness(required)
    }

    /// `runners_per_vm` after the cap of the strictest account: one figure for the whole scale plan.
    var effectiveRunnersPerVM: Int {
        let mode = Self.requiredMode(config: config, account: nil)
        return IsolationPolicy.make(mode, explicit: false).effectiveRunnersPerVM(max(1, config.runnersPerVM))
    }

    /// Records on a new instance what it is about to be built with.
    func stampIsolation(_ record: inout VMRecord) {
        guard record.runtimeID != .host else { return }
        let mode = Self.requiredMode(config: config, account: record.platform)
        record.isolation = mode.rawValue
        record.runners = IsolationPolicy.make(mode, explicit: false).effectiveRunnersPerVM(effectiveRunnersPerVM)
    }

    /// How many runners the instance `id` registers: what it was stamped with, else the configured number.
    func runnerCount(of id: String) -> Int {
        max(1, store.all.first { $0.id == id }?.runners ?? config.runnersPerVM)
    }

    /// The policy `record`'s instance is provisioned and registered with. The origin is always unknown: the jobs it
    /// will be handed are not known when it is built, so its cache layer is never one a promotion could vouch for.
    static func policy(of record: VMRecord) -> IsolationPolicy {
        guard record.isolation != nil else { return .standard }
        return .make(builtMode(record), explicit: false, origin: .unknown)
    }

    /// A `strict` instance serves one job whatever `vm.ephemeral` says.
    func isEphemeral(_ id: String) -> Bool {
        if config.vm.ephemeral { return true }
        return store.all.first { $0.id == id }.map { Self.builtMode($0) == .strict } ?? false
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
