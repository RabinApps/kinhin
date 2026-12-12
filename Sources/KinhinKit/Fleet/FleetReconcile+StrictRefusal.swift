import Foundation

// FleetEngine — pools `isolation: strict` refuses (`StrictRefusal`): their jobs wait. They are left out of the scale
// plan, as unbuilt pools are, so they cause no failed starts and no spawn backoff that would hold other pools.
extension FleetEngine {
    /// Why an instance of `runtime` (and named container pool `pool`) may not be started for `account`; nil when it
    /// may. `account` nil takes the strictest of all accounts.
    func strictRefusal(runtime: RuntimeID, pool: String?, account: String?) -> StrictRefusal? {
        guard Self.requiredMode(config: config, account: account) == .strict else { return nil }
        switch runtime {
        case .docker: return (runtimesByRuntime[.docker] as? DockerRuntime)?.strictRefusal
        case .appleContainer:
            let instance = pool.flatMap { containerPoolRuntimes[$0] } ?? runtimesByRuntime[.appleContainer]
            return (instance as? AppleContainerRuntime)?.strictRefusal
        case .tart, .host: return nil
        }
    }

    /// Takes the queued jobs and `min_idle` floors that only a refused pool could serve out of `input`.
    func excludeStrictRefusals(from input: inout ScalePlan.Input) {
        let pools = config.container?.pools.map(\.name) ?? []
        let accounts = config.accounts.map(\.name)
        for account in Set(accounts).union(input.demand.keys) {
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
        // A floor names no account: it goes only when no account may use the pool.
        input.minIdle = input.minIdle.filter { key, _ in
            let pool = key.pool.isEmpty ? nil : key.pool
            return accounts.isEmpty
                || accounts.contains { strictRefusal(runtime: key.runtime, pool: pool, account: $0) == nil }
        }
        let closed = pools.filter { name in
            !accounts.isEmpty
                && accounts.allSatisfy { strictRefusal(runtime: .appleContainer, pool: name, account: $0) != nil }
        }
        input.unavailableContainerPools.formUnion(closed)
    }

    /// Says once, in the log and the status, which config entries start nothing.
    func publishStrictRefusals() async {
        let entries = config.strictRefusedEntries(isMacOSHost: HostPlatform.hasMacRuntimes)
        guard !entries.isEmpty else { return }
        let message =
            "isolation: strict refuses \(entries.map(\.key).joined(separator: ", ")); jobs that need strict wait there "
            + "(kinhin doctor says why)"
        await statusBox.modify { status in
            guard status.alerts?.contains(where: { $0.source == "isolation" }) != true else { return }
            Log.warn("engine", message)
            status.setAlert("isolation", message)
        }
    }
}
