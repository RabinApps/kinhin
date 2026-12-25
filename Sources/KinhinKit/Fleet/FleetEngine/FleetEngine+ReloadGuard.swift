import Foundation

// FleetEngine — a config reload never ends a job or an instance: what a new config may not take away.
extension FleetEngine {
    /// Throws `EngineError.reloadRefused` when an engine built from `new` could not go on with every instance this one
    /// has. It would remove those whose account is gone, or is now another place where their runners are unknown, and
    /// lose track of those whose runtime it does not have.
    public func requireKeepsInstances(under new: KinhinConfig) throws {
        if let reason = reloadRefusal(for: new) { throw EngineError.reloadRefused(reason) }
    }

    /// Why `new` may not replace this engine's config now; nil when it may. It also holds for a fleet that did not
    /// start: its instances are still there for the next start. Not for one the user stopped, nor for an engine that
    /// the host lock refused, whose store lists the instances of another process.
    func reloadRefusal(for new: KinhinConfig) -> String? {
        guard !runState.withLock({ $0.stopped }), !hostClaimRefused.withLock({ $0 }) else { return nil }
        let active = store.all.filter { $0.phase.isActive }
        let isAnyLeft = config.accounts.contains { Self.leaves(account: $0.name, old: config, new: new) }
        // A pooled instance belongs to no account until a job claims it.
        let left = active.filter { $0.pooled != true }.compactMap { record -> String? in
            // One adopted without its record can run a job of any account, though recovery looks it up as GitHub's.
            guard let account = record.platform else { return isAnyLeft ? "account not known" : nil }
            return Self.leaves(account: account, old: config, new: new) ? account : nil
        }
        let homeless = active.compactMap { record -> String? in
            let runtime = record.runtimeID ?? .tart
            return Self.hasRuntime(runtime, in: new) ? nil : runtime.rawValue
        }
        var reasons: [String] = []
        if !left.isEmpty {
            reasons.append(
                "the new config removes or moves an account that still has instances: \(Self.counts(of: left))")
        }
        if !homeless.isEmpty {
            reasons.append(
                "the new config has no section or route for a runtime that still has instances: "
                    + Self.counts(of: homeless))
        }
        return reasons.isEmpty ? nil : Self.refusal(reasons.joined(separator: "; "))
    }

    /// Why `replacement`, whose accounts were just connected, may not take over; nil when it may. An instance whose
    /// account this engine serves but the replacement could not connect would be given up, also in the middle of a job.
    func lostForgeRefusal(for replacement: FleetEngine) async -> String? {
        let lost = Set(replacement.detachedAccounts().map(\.name)).intersection(forges.keys)
        let left = store.all.filter { $0.phase.isActive && $0.pooled != true }
            .map { $0.platform ?? ForgeID.github.rawValue }.filter(lost.contains)
        guard !left.isEmpty else { return nil }
        let why = await replacement.status(includeUsage: false).lastError.map { " (\($0))" } ?? ""
        return Self.refusal("an account that still has instances did not connect: \(Self.counts(of: left))\(why)")
    }

    /// Undoes `markRunning()` and `prepareStart()` of a replacement that does not take over.
    func abandonStart() async {
        runState.withLock { $0.running = false }
        await stopAttachedListeners()
    }

    /// Whether `new` has no `account`, or has it on another forge, server or scope than `old`.
    private static func leaves(account: String, old: KinhinConfig, new: KinhinConfig) -> Bool {
        guard let after = new.accounts.first(where: { $0.name == account }) else { return true }
        guard let before = old.accounts.first(where: { $0.name == account }) else { return false }
        return before.forge != after.forge || before.instance != after.instance || before.scope != after.scope
    }

    /// Whether an engine built from `config` can drive instances of `runtime`. A section that is only switched off
    /// keeps its runtime, so its instances finish.
    private static func hasRuntime(_ runtime: RuntimeID, in config: KinhinConfig) -> Bool {
        switch runtime {
        case .tart: return true
        case .appleContainer: return config.container != nil
        case .docker: return config.docker != nil
        case .host: return config.hostRoutesConfigured
        }
    }

    /// "github (2 instances), work (1 instance)".
    private static func counts(of names: [String]) -> String {
        Dictionary(grouping: names) { $0 }.sorted { $0.key < $1.key }
            .map { "\($0.key) (\($0.value.count) instance\($0.value.count == 1 ? "" : "s"))" }
            .joined(separator: ", ")
    }

    private static func refusal(_ reason: String) -> String {
        "\(reason). They and their jobs go on with the current config. Reload again (in the app, save again) when they "
            + "are gone, or stop the fleet first"
    }
}
