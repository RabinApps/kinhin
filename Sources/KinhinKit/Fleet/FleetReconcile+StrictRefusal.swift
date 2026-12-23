import Foundation

// FleetEngine — pools and accounts `isolation: strict` refuses (`StrictRefusal`): their jobs wait. They are left out
// of the scale plan, as unbuilt pools are, so they cause no failed starts and no spawn backoff that would hold others.
extension FleetEngine {
    /// Why an instance of `runtime` (and named container pool `pool`) may not be started for `account`; nil when it
    /// may. `account` nil takes the strictest of all accounts.
    func strictRefusal(
        runtime: RuntimeID, pool: String?, image: String? = nil, account: String?
    ) -> StrictRefusal? {
        if let refusal = strictForgeRefusal(account: account) { return refusal }
        if let refusal = oneJobVMRefusal(runtime: runtime, account: account) { return refusal }
        if let account, config.needsOutsideRunner(account: account) {
            if runtime == .tart, outsideRefusedImages(account: account).contains(image ?? "") {
                return .outsideImageRefusal(served: servedPairings, isMacOSHost: isMacOSHost)
            }
            // A container that may serve its steps is then refused only for what the pool itself is.
            let refusal = StrictRefusal.outsideRunner(on: runtime, served: servedPairings, isMacOSHost: isMacOSHost)
            if let refusal { return refusal }
            if runtime == .tart { return nil }
        }
        guard Self.requiredMode(config: config, account: account) == .strict else { return nil }
        switch runtime {
        case .docker: return (runtimesByRuntime[.docker] as? DockerRuntime)?.strictRefusal
        case .appleContainer:
            let instance = pool.flatMap { containerPoolRuntimes[$0] } ?? runtimesByRuntime[.appleContainer]
            return (instance as? AppleContainerRuntime)?.strictRefusal
        case .tart, .host: return nil
        }
    }

    /// Why `account` gets no runner at all: its forge (`KinhinConfig.strictForgeRefusal`), or its server's release in
    /// a fleet with no `strict` container. nil `account` (a warm instance) is refused only when every account is.
    func strictForgeRefusal(account: String?) -> StrictRefusal? {
        guard let account else {
            let all = config.accounts.map { strictForgeRefusal(account: $0.name) }
            return all.contains(nil) ? nil : all.first.flatMap { $0 }
        }
        // What the config alone says for such an account, with what Tart said of its images and this engine's pairings.
        if config.needsOutsideRunner(account: account) {
            return config.outsideRunnerRefusal(
                account: account, linuxImages: linuxTartImages, served: servedPairings, isMacOSHost: isMacOSHost)
        }
        if let refusal = config.strictForgeRefusal(account: account, isMacOSHost: isMacOSHost) { return refusal }
        guard servedByOneJobServer(account: account), !hasStrictContainer else { return nil }
        return .oneJobServer(releaseUnread: oneJobReleaseUnread(account: account))
    }

    /// Whether `account` is `strict` and its server has not shown that it limits a runner to one job, so only a
    /// `strict` container, which hides the runner's credential from its job, may serve it.
    private func servedByOneJobServer(account: String) -> Bool {
        oneJobUnconfirmed(account: account) && Self.requiredMode(config: config, account: account) == .strict
    }

    /// Whether `account`'s server, whose release decides it (`Forge.oneJobDependsOnRelease`), said it cannot limit a
    /// runner to one job or has not said yet: an unread release counts as an old one, so a failed version request
    /// never lets a VM or host runner register with credentials that outlive its job. False with no forge attached:
    /// nothing registers for it then.
    func oneJobUnconfirmed(account: String) -> Bool {
        guard let forge = forges[account], forge.oneJobDependsOnRelease else { return false }
        return forge.runnersLimitedToOneJob != true
    }

    /// Whether `account`'s server is refused because its release was not read, not because it is old.
    private func oneJobReleaseUnread(account: String) -> Bool {
        guard let forge = forges[account] else { return false }
        return forge.oneJobDependsOnRelease && forge.runnersLimitedToOneJob == nil
    }

    /// Why such an account's runner may not start on `runtime`: in a VM its job can be root, and on the host it runs
    /// as the runner's user. nil `account` (a warm instance) is refused only when every account is.
    func oneJobVMRefusal(runtime: RuntimeID, account: String?) -> StrictRefusal? {
        guard runtime == .tart || runtime == .host else { return nil }
        guard let account else {
            let all = config.accounts.map { oneJobVMRefusal(runtime: runtime, account: $0.name) }
            return all.contains(nil) ? nil : all.first.flatMap { $0 }
        }
        guard servedByOneJobServer(account: account) else { return nil }
        return .oneJobServerInVM(on: runtime, releaseUnread: oneJobReleaseUnread(account: account))
    }

    /// Whether some `strict` container takes jobs (`KinhinConfig.hasStrictContainer`), as this fleet's runtimes say.
    var hasStrictContainer: Bool {
        if config.activeDocker != nil, let docker = runtimesByRuntime[.docker] as? DockerRuntime,
            docker.strictRefusal == nil
        {
            return true
        }
        return (config.activeContainer?.enabledPools ?? []).contains { pool in
            let instance = (pool.isNamed ? containerPoolRuntimes[pool.name] : nil) ?? runtimesByRuntime[.appleContainer]
            guard let apple = instance as? AppleContainerRuntime else { return false }
            return apple.strictRefusal == nil
        }
    }

    /// The accounts whose server cannot limit a runner to one job, as its forge said, or has not said yet.
    private var oneJobUnenforcedAccounts: Set<String> {
        Set(config.accounts.map(\.name).filter { oneJobUnconfirmed(account: $0) })
    }

    /// The Tart images Tart said are Linux ("" = the base image).
    private var linuxTartImages: Set<String> { Set(guestKinds.withLock { $0 }.filter { !$0.value }.keys) }

    private func outsideRefusedImages(account: String) -> Set<String> {
        config.outsideRefusedImages(account: account, linuxImages: linuxTartImages, served: servedPairings)
    }

    /// Whether no account may use an ordinary VM, so a warm one has nobody to serve.
    var everyAccountNeedsOutsideRunner: Bool {
        !config.accounts.isEmpty && config.outsideRunnerAccounts.count == config.accounts.count
    }

    /// Takes the queued jobs and `min_idle` floors that only a refused pool could serve out of `input`.
    func excludeStrictRefusals(from input: inout ScalePlan.Input) {
        let pools = config.container?.pools.map(\.name) ?? []
        let accounts = config.accounts.map(\.name)
        excludeRefusedForges(from: &input)
        for account in Set(accounts).union(input.demand.keys) {
            if refusesHost(account: account) || strictRefusal(runtime: .host, pool: nil, account: account) != nil {
                input.demand[account]?[.host] = nil
            }
            if oneJobVMRefusal(runtime: .tart, account: account) != nil {
                let images = (input.perAccount.images[account] ?? [:]).keys.filter { !$0.isEmpty }
                for image in images.sorted() + [""] { input.exclude(tartImage: image, account: account) }
            }
            if strictRefusal(runtime: .docker, pool: nil, account: account) != nil {
                input.demand[account]?[.docker] = nil
            }
            if pools.isEmpty, strictRefusal(runtime: .appleContainer, pool: nil, account: account) != nil {
                input.demand[account]?[.appleContainer] = nil
            }
            for name in pools where strictRefusal(runtime: .appleContainer, pool: name, account: account) != nil {
                input.exclude(containerPool: name, account: account)
            }
        }
        excludeOutsideRunners(from: &input)
        excludeOneJobVMs(from: &input)
        // A floor names no account: it goes only when no account may use the pool.
        input.minIdle = input.minIdle.filter { key, _ in
            let pool = key.pool.isEmpty ? nil : key.pool
            return accounts.isEmpty
                || accounts.contains {
                    strictRefusal(runtime: key.runtime, pool: pool, image: key.image, account: $0) == nil
                }
        }
        let closed = pools.filter { name in
            !accounts.isEmpty
                && accounts.allSatisfy { strictRefusal(runtime: .appleContainer, pool: name, account: $0) != nil }
        }
        input.unavailableContainerPools.formUnion(closed)
    }

    /// Tells the plan which accounts use no ordinary VM, and takes their jobs for a Linux image out of the demand.
    private func excludeOutsideRunners(from input: inout ScalePlan.Input) {
        let accounts = config.outsideRunnerAccounts
        guard !accounts.isEmpty else { return }
        for account in accounts {
            let refused = outsideRefusedImages(account: account)
            input.outsideRunners[account] = refused
            for image in refused { input.exclude(tartImage: image, account: account) }
        }
        let containers = config.outsideRunnersInContainers(served: servedPairings)
        let docker = config.outsideRunnersOnDocker(served: servedPairings, isMacOSHost: isMacOSHost)
        input.outsideRunnersInContainers = containers
        input.outsideRunnersOnDocker = docker
        if everyAccountNeedsOutsideRunner {
            input.warmPool = [:]
            // A `min_runners` top-up starts on the default runtime, where none of them could register.
            let servesDefault =
                input.defaultRuntime == .tart || (containers && input.defaultRuntime == .appleContainer)
                || (docker && input.defaultRuntime == .docker)
            if !servesDefault, input.existingPools.contains(.tart) {
                input.defaultRuntime = .tart
            } else if !servesDefault, containers, input.existingPools.contains(.appleContainer) {
                input.defaultRuntime = .appleContainer
            } else if !servesDefault, docker, input.existingPools.contains(.docker) {
                input.defaultRuntime = .docker
            }
        }
    }

    /// With no account a VM may serve (their servers cannot limit a runner to one job), keeps no warm VM and tops
    /// `min_runners` up in a `strict` container instead.
    private func excludeOneJobVMs(from input: inout ScalePlan.Input) {
        let accounts = config.accounts.map(\.name)
        guard !accounts.isEmpty, accounts.allSatisfy({ oneJobVMRefusal(runtime: .tart, account: $0) != nil }) else {
            return
        }
        input.warmPool = [:]
        guard input.defaultRuntime == .tart || input.defaultRuntime == .host else { return }
        if let runtime = [RuntimeID.appleContainer, .docker].first(where: { runtime in
            input.existingPools.contains(runtime)
                && accounts.contains { strictRefusal(runtime: runtime, pool: nil, account: $0) == nil }
        }) {
            input.defaultRuntime = runtime
        }
    }

    /// Takes refused accounts out of the candidates for a new instance, `min_runners` top-ups included. Their queued
    /// jobs never enter the demand (`pollDemand`). With no other account there is nothing to start at all.
    private func excludeRefusedForges(from input: inout ScalePlan.Input) {
        let refused = config.accounts.map(\.name).filter { strictForgeRefusal(account: $0) != nil }
        guard !refused.isEmpty else { return }
        input.attached.subtract(refused)
        for account in refused { input.demand[account] = nil }
        guard refused.count == config.accounts.count else { return }
        input.minRunners = 0
        input.minIdle = [:]
        input.warmPool = [:]
    }

    /// Says once, in the log and the status, which config entries start nothing.
    func publishStrictRefusals() async {
        recordOneJobSupport()
        var keys = config.strictRefusedEntries(isMacOSHost: isMacOSHost, oneJobUnenforced: oneJobUnenforcedAccounts)
            .map(\.key)
        for account in config.accounts.map(\.name)
        where strictForgeRefusal(account: account) != nil && !keys.contains("accounts.\(account)") {
            keys.append("accounts.\(account)")
        }
        guard !keys.isEmpty else {
            await statusBox.modify { $0.setAlert("isolation", nil) }
            return
        }
        let message =
            "isolation: strict refuses \(keys.joined(separator: ", ")); jobs that need strict wait there "
            + "(kinhin doctor says why; isolation: shared lets them run)"
        await statusBox.modify { status in
            guard status.alerts?.contains(where: { $0.source == "isolation" && $0.message == message }) != true
            else { return }
            Log.warn("engine", message)
            status.setAlert("isolation", message)
        }
    }

    /// Tells `kinhin doctor`, another process, which accounts' servers cannot limit a runner to one job.
    private func recordOneJobSupport() {
        guard let oneJobDirectory else { return }
        for (account, forge) in forges {
            guard let supported = forge.runnersLimitedToOneJob else { continue }
            OneJobEnforcement.record(account: account, enforced: supported, in: oneJobDirectory)
        }
    }
}
