import Foundation

/// The deterministic rules: which fixes answer which problem, in the order to
/// try them, and which fixes the advisor may choose from when no rule
/// answers. Pure, so every rule is unit-tested without an engine.
enum HealingPlaybook {
    /// What the rules need to know beyond the signal.
    struct Context: Sendable, Equatable {
        /// `toolchain_cache.auto_prune`: the user lets kinhin prune the cache.
        var cacheAutoPrune: Bool
        /// `healing.idle_reclaim`: `off` takes the reclaim out of the rules.
        var idleReclaim: KinhinConfig.HealingConfig.IdleReclaim = .auto
        /// `tart_cache:` bounds Tart's OCI pull cache (`TartCacheConfig.isBounded`). Independent of `cacheAutoPrune`.
        var tartCacheBounded: Bool = false
        /// Whether this host can install Tart (`HealingHostActions.canInstallTart`).
        var tartInstallable: Bool = true
        /// Whether kinhin can install Docker by itself (`HealingHostActions.canInstallDocker`): on Linux it needs sudo.
        var dockerInstallable: Bool = true
    }

    /// The fixes to try for `signal`, first to last. Empty: no rule covers it
    /// (the advisor may be asked, or the problem is surfaced as is).
    static func remediations(for signal: HealingSignal, context: Context) -> [Remediation] {
        switch signal.kind {
        case .instanceGone:
            return [Remediation(.recycleInstance, subject: signal.subject)]
        case .teardownStuck:
            return [Remediation(.inspectInstance, subject: signal.subject)]
        case .diskPressure:
            return diskPressureFixes(context)
        case .spawnFailures:
            return spawnFailureFixes(signal, context)
        case .accountDetached:
            if signal.evidence == .authRejected { return [Remediation(.replaceToken, subject: signal.subject)] }
            return [Remediation(.retryForgeAttach, subject: signal.subject)]
        case .credentials:
            return [Remediation(.replaceToken, subject: signal.subject)]
        case .queueUnreadable, .reconcileFailing:
            return []
        case .setupCheck:
            return setupFixes(signal, context)
        case .imageStale:
            return [Remediation(.updateImage, subject: signal.subject)]
        case .hostPressure, .fleetIdle:
            // The pressured resource rides along as the subject, so the reclaim records what triggered it.
            let resource = signal.kind == .hostPressure ? signal.subject : nil
            return context.idleReclaim == .off ? [] : [Remediation(.reclaimIdleInstances, subject: resource)]
        }
    }

    /// How long a problem must persist before anything acts on it: a queue
    /// read that fails once, or a teardown that fails once, heals by itself.
    static func minimumAge(of kind: HealingSignal.Kind) -> TimeInterval {
        switch kind {
        case .instanceGone, .diskPressure, .spawnFailures, .credentials, .setupCheck, .imageStale: return 0
        // The grace period (`healing.idle_grace`) is already spent when the signal is raised.
        case .fleetIdle: return 0
        // The window (`HostPressureWindow`) already holds the signal back until pressure is sustained.
        case .hostPressure: return 0
        case .accountDetached: return 60
        case .queueUnreadable, .reconcileFailing: return 120
        case .teardownStuck: return 600
        }
    }

    /// The allowlist the advisor chooses from for `signal`: fixes that fit
    /// its subject. The advisor may also choose nothing.
    static func candidates(for signal: HealingSignal, context: Context) -> [Remediation] {
        switch signal.kind {
        case .instanceGone:
            return [Remediation(.recycleInstance, subject: signal.subject)]
        case .spawnFailures:
            guard let runtime = signal.subject.flatMap(RuntimeID.init(rawValue:)) else { return [] }
            var fixes: [Remediation] = []
            if runtime != .docker || context.dockerInstallable {
                fixes.append(Remediation(.repairRuntime, subject: runtime.rawValue))
            }
            if runtime == .appleContainer { fixes.append(Remediation(.startContainerSystem)) }
            if runtime == .tart { fixes += tartRepair(context) }
            fixes.append(Remediation(.pruneImages))
            return fixes
        case .accountDetached, .queueUnreadable:
            return [Remediation(.retryForgeAttach, subject: signal.subject)]
        case .diskPressure, .reconcileFailing:
            return diskPressureFixes(context)
        case .credentials, .setupCheck, .teardownStuck, .imageStale, .hostPressure, .fleetIdle:
            // Tokens, setup, a stuck teardown, an image update, host pressure and an idle fleet each have one answer:
            // nothing for a model to pick.
            return []
        }
    }

    // MARK: - Per-kind rules

    /// Disk pressure: the toolchain cache (when the user lets kinhin prune it), then Tart's OCI cache (when
    /// `tart_cache:` bounds it), then surplus images. Neither cache rule depends on the other.
    private static func diskPressureFixes(_ context: Context) -> [Remediation] {
        var fixes: [Remediation] = []
        if context.cacheAutoPrune { fixes.append(Remediation(.pruneToolchainCache)) }
        if context.tartCacheBounded { fixes.append(Remediation(.pruneTartCache)) }
        fixes.append(Remediation(.pruneImages))
        return fixes
    }

    /// The Tart repair, offered only where Tart can be installed: its brew formula needs macOS 26.
    private static func tartRepair(_ context: Context) -> [Remediation] {
        context.tartInstallable ? [Remediation(.repairTart)] : []
    }

    /// Installing Docker, left to the user where it needs sudo.
    private static func dockerInstall(_ context: Context) -> Remediation {
        context.dockerInstallable
            ? Remediation(.repairRuntime, subject: RuntimeID.docker.rawValue)
            : Remediation(.reviewSetup, subject: "install_docker")
    }

    private static func spawnFailureFixes(_ signal: HealingSignal, _ context: Context) -> [Remediation] {
        switch signal.evidence {
        case .runtimeMissing:
            return signal.subject == RuntimeID.docker.rawValue
                ? [dockerInstall(context)] : [Remediation(.repairRuntime, subject: signal.subject)]
        case .containerSystemStopped: return [Remediation(.startContainerSystem)]
        case .tartKilledOnLaunch, .tartBroken: return tartRepair(context)
        default: return []
        }
    }

    /// Setup checks by their stable action ids (`SetupAction`).
    private static func setupFixes(_ signal: HealingSignal, _ context: Context) -> [Remediation] {
        guard let action = signal.setupAction else { return [] }
        switch action {
        case "start_container_system": return [Remediation(.startContainerSystem)]
        case "install_tart": return [Remediation(.repairRuntime, subject: RuntimeID.tart.rawValue)]
        case "reinstall_tart", "rollback_tart": return tartRepair(context)
        case "install_docker": return [dockerInstall(context)]
        case "install_container_cli":
            return [Remediation(.repairRuntime, subject: RuntimeID.appleContainer.rawValue)]
        case "install_host_agent": return [Remediation(.repairRuntime, subject: RuntimeID.host.rawValue)]
        case "enter_account_token", "replace_account_token":
            let account = signal.subject.map { $0.replacingOccurrences(of: "account-token-", with: "") }
            return [Remediation(.replaceToken, subject: account)]
        case "prepare_image", "prepare_container_image", "prepare_docker_image":
            return [Remediation(.prepareImage, subject: signal.subject)]
        default:
            return [Remediation(.reviewSetup, subject: action)]
        }
    }
}
