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
        if let account, config.needsOutsideRunner(account: account) {
            if runtime == .tart, outsideRefusedImages(account: account).contains(image ?? "") {
                return .outsideRunnerOnLinuxVM
            }
            return .outsideRunner(on: runtime)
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

    /// Why `account` gets no runner at all: its forge (`KinhinConfig.strictForgeRefusal`) or its server's release.
    /// nil `account` (a warm instance) is refused only when every account is.
    func strictForgeRefusal(account: String?) -> StrictRefusal? {
        guard let account else {
            let all = config.accounts.map { strictForgeRefusal(account: $0.name) }
            return all.contains(nil) ? nil : all.first.flatMap { $0 }
        }
        if let refusal = config.strictForgeRefusal(account: account) { return refusal }
        if config.needsOutsideRunner(account: account) {
            return config.outsideRunnerRefusal(account: account, linuxImages: linuxTartImages)
        }
        guard forges[account]?.runnersLimitedToOneJob == false,
            Self.requiredMode(config: config, account: account) == .strict
        else { return nil }
        return .oneJobServer
    }

    /// The Tart images Tart said are Linux ("" = the base image).
    private var linuxTartImages: Set<String> { Set(guestKinds.withLock { $0 }.filter { !$0.value }.keys) }

    private func outsideRefusedImages(account: String) -> Set<String> {
        config.outsideRefusedImages(account: account, linuxImages: linuxTartImages)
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
        if everyAccountNeedsOutsideRunner {
            input.warmPool = [:]
            // A `min_runners` top-up starts on the default runtime, where none of them could register.
            if input.existingPools.contains(.tart) { input.defaultRuntime = .tart }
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
        var keys = config.strictRefusedEntries(isMacOSHost: HostOS.current == .macOS).map(\.key)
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
