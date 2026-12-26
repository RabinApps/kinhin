import Foundation

// MARK: - Section mappers (filesystem reads and JSON section shapes)

extension DoctorReportBuilder {
    /// Measures the host toolchain cache: usability, total bytes, and the
    /// per-ecosystem breakdown for the directories the config's selection
    /// maps to (or all populated top-level directories when nothing is
    /// selected). Pure filesystem reads — never creates or deletes anything.
    /// Public so the human doctor prints exactly the JSON document's data.
    public static func toolchainCacheSection(config: KinhinConfig?) -> DoctorReport.ToolchainCacheSection {
        let root = Paths.toolchainCache
        let fm = FileManager.default
        var isDir: ObjCBool = false
        var isUsable = fm.fileExists(atPath: root.path, isDirectory: &isDir) && isDir.boolValue
        if isUsable, !fm.isWritableFile(atPath: root.path) {
            isUsable = false
        }
        guard isUsable else {
            let shareCacheOn = config?.sharesToolchainCache ?? false
            return DoctorReport.ToolchainCacheSection(
                root: root.path, usable: false, sharedWithRunners: shareCacheOn,
                warning: shareCacheOn, totalBytes: 0, ecosystems: []
            )
        }

        // The subdirectories the projects' toolchain selections map to
        // (Linux path irrelevant here — subdirectories are shared).
        let dirs = (config?.projects ?? []).compactMap(\.toolchains).flatMap {
            ToolchainCatalog.selection(from: $0).cacheEnvs.map(\.subdirectory)
        }
        let selected: [String]? = dirs.isEmpty ? nil : Array(Set(dirs)).sorted()

        var ecosystems: [DoctorReport.ToolchainCacheSection.Ecosystem] = []
        var total: Int64 = 0
        if let selected {
            for directory in selected {
                let bytes = Self.directorySize(at: root.appendingPathComponent(directory))
                ecosystems.append(.init(directory: directory, bytes: bytes))
                total += bytes
            }
        } else {
            // No selection: report every populated top-level directory. An
            // unreadable cache root simply reports as empty ("no cache yet").
            let children =
                // An unreadable cache root reports as empty, as the comment above says.
                (try? fm.contentsOfDirectory(
                    at: root, includingPropertiesForKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey])) ?? []
            for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let bytes = Self.directorySize(at: child)
                guard bytes > 0 else { continue }
                ecosystems.append(.init(directory: child.lastPathComponent, bytes: bytes))
                total += bytes
            }
        }
        let shareCacheOn = config?.sharesToolchainCache ?? false
        let warning = shareCacheOn && total == 0
        return DoctorReport.ToolchainCacheSection(
            root: root.path, usable: true, sharedWithRunners: shareCacheOn,
            warning: warning, totalBytes: total, ecosystems: ecosystems
        )
    }

    /// Recursive byte size of a directory (0 when missing). Follows the
    /// same pruning-friendly convention: regular files only.
    static func directorySize(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey])
        else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            // A file that cannot be stat'ed mid-walk is skipped; the size
            // report is advisory, not a correctness boundary.
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                values.isRegularFile == true
            else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }

    /// The isolation and transport posture of the config: whether runner VMs
    /// are Softnet-isolated, which accounts send a token over plain http,
    /// and whether the shared cache is writable by every job.
    public static func securitySection(
        config: KinhinConfig?, softnetInstalled: Bool? = nil, tartHealthy: Bool = true,
        hostKeyUnpinned: String? = nil, tokenFileIsPlain: Bool = false, usesTart: Bool = true,
        softnetHasRules: Bool? = nil, isMacOSHost: Bool? = nil, oneJobUnenforced: [String] = [],
        hostScopeRefused: [String] = [], softnetRunsAsRoot: Bool? = nil, tartHasRules: Bool? = nil,
        containerHasVMInit: Bool? = nil, runtimeAdvisories: [String] = [],
        outsideRunnerPrerequisiteMissing: String? = nil
    ) -> DoctorReport.SecuritySection? {
        guard let config else { return nil }
        let macHost = isMacOSHost ?? (HostOS.current == .macOS)
        // Softnet is on for every runner VM with `tart_softnet`, or when each of them is `strict`.
        let enabled =
            config.tartSoftnet == true || (usesTart && config.runnerIsolationModes.allSatisfy { $0 == .strict })
        let required = enabled || needsSoftnet(config: config, usesTart: usesTart, isMacOSHost: macHost)
        let installed = softnetInstalled ?? (Paths.findExecutable(named: "softnet", override: nil) != nil)
        var warnings: [String] = []
        var fix: String?
        if required, !installed {
            fix =
                "run `kinhin setup repair tart` to install Softnet, then give it root (one-time): "
                + TartHealthProbe.softnetRootSetup
        } else if softnetHasRules == false, needsSoftnet(config: config, usesTart: usesTart, isMacOSHost: macHost) {
            // A strict VM boots with allow and block rules, which an older Softnet rejects.
            fix = "brew upgrade openai/tools/softnet (then repeat Tart's Softnet setup)"
        } else if tartHasRules == false, needsSoftnet(config: config, usesTart: usesTart, isMacOSHost: macHost) {
            fix = "brew upgrade openai/tools/tart (isolation: strict needs --net-softnet-block)"
        } else if containerHasVMInit == false, config.runnerIsolationModes.contains(.strict) {
            fix = "upgrade Apple container to 1.7 or later (isolation: strict needs it for its network firewall)"
        }
        if let outsideRunnerPrerequisiteMissing {
            fix = fix ?? outsideRunnerPrerequisiteMissing
            warnings.append("strict Bitbucket jobs wait: \(outsideRunnerPrerequisiteMissing)")
        }
        if required, installed, softnetRunsAsRoot == false {
            warnings.append(
                "Softnet is not set-user-ID root: Tart VMs that need it start only if sudo runs it without a password (follow Tart's Softnet setup)"
            )
        }
        if !enabled, usesTart, tartHealthy {
            let scope = required ? "runner VMs that are not isolation: strict" : "runner VMs"
            warnings.append(
                "\(scope) share one virtual network (tart_softnet is off): a job can reach other runner VMs and your LAN. Fine for trusted code; for outside PRs set tart_softnet: true (docs/security.md)"
            )
        }
        if let hostKeyUnpinned {
            let remedy = "Re-run `kinhin image prepare` to refresh the image's guest agent"
            let advice =
                enabled
                ? "Softnet keeps other runner VMs off its network, but its identity was not verified. \(remedy)"
                : "A hostile VM on a shared network could impersonate it. \(remedy), or set tart_softnet: true"
            warnings.append(
                "the last runner VM's SSH host key could not be pinned (\(hostKeyUnpinned)): the host connected without host key verification. \(advice) (docs/security.md)"
            )
        }
        // Only Linux hosts keep tokens in a file; the caller passes false elsewhere.
        if tokenFileIsPlain {
            warnings.append(
                "tokens are stored in a plain owner-only file: store one again in a terminal and answer yes to encrypt them all, or set KINHIN_TOKEN_KEY, KINHIN_TOKEN_KEY_FILE or KINHIN_TOKEN_SEAL=systemd-creds (docs/security.md)"
            )
        }
        let insecure = config.accounts.filter(\.sendsTokenOverPlainHTTP).map(\.name)
        for name in insecure {
            warnings.append(
                "account '\(name)' sends its access token over plain http (allow_insecure_http): use https if you can")
        }
        for account in hostScopeRefused {
            warnings.append(
                "account '\(account)' covers many repositories, so it gets no host runner and its kinhin-host jobs wait. Give it a single-repository scope, or remove the runtime: host route (docs/security.md)"
            )
        }
        let posture = isolationPosture(config: config, usesTart: usesTart, isMacOSHost: macHost)
        let sharedCache = config.projects.contains {
            $0.shareCache == true && config.configuredIsolation(repository: $0.pattern) == .off
        }
        if sharedCache {
            warnings.append(
                "a project has share_cache on with isolation: none: its jobs write the shared cache itself, and it holds binaries other jobs run. Use isolation: shared (a private copy per job) or strict (no cache) (docs/security.md)"
            )
        }
        for scope in posture.unisolated {
            warnings.append("isolation: none for \(scope): jobs there get no isolation from the Mac or each other")
        }
        for name in posture.sharedGuestsWithoutRunnerUsers {
            warnings.append(
                "account '\(name)' shares VMs between runners (runners_per_vm \(posture.runnersPerVM)) and its forge does not keep them apart: runners in one VM can read each other's credentials"
            )
        }
        warnings += config.strictSharingNotes
        warnings += runtimeAdvisories
        // An account whose server cannot limit a runner to one job is named here: refused on its VMs and the host, or
        // outright without a `strict` container.
        let refused = config.strictRefusedEntries(isMacOSHost: macHost, oneJobUnenforced: Set(oneJobUnenforced))
        for entry in refused {
            warnings.append(
                "\(entry.key): no runner starts from it under isolation: strict (\(entry.refusal.reasons.joined(separator: "; "))). \(entry.refusal.remedy) (docs/isolation.md)"
            )
        }
        return DoctorReport.SecuritySection(
            softnetEnabled: enabled, softnetInstalled: installed, ok: fix == nil && refused.allSatisfy(\.isPartial),
            fix: fix,
            insecureHTTPAccounts: insecure, sharedCacheWritable: sharedCache, warnings: warnings,
            hostKeyUnpinned: hostKeyUnpinned, isolation: posture, softnetRequired: required)
    }

    /// Whether the file is owned by root with the set-user-ID bit, as Tart's Softnet setup leaves it.
    static func isSetUIDRoot(_ path: String) -> Bool {
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        // A file that cannot be read is reported as not set up, which only adds a warning.
        let attributes = try? FileManager.default.attributesOfItem(atPath: resolved)
        let owner = (attributes?[.ownerAccountID] as? NSNumber)?.intValue
        let mode = (attributes?[.posixPermissions] as? NSNumber)?.intValue ?? 0
        return owner == 0 && mode & 0o4000 != 0
    }

    /// Whether this Tart takes Softnet rules; nil when it cannot be asked.
    static func tartAcceptsRules(_ path: String, shell: ShellRunning) async -> Bool? {
        do {
            let result = try await shell.run([path, "run", "--help"], cwd: nil, timeout: 20)
            return result.succeeded ? result.stdout.contains("--net-softnet-block") : nil
        } catch {
            return nil
        }
    }

    /// Whether this Apple container names an init image (1.7 or later); nil when it cannot be asked.
    static func containerNamesVMInit(_ path: String, shell: ShellRunning) async -> Bool? {
        do {
            let result = try await shell.run(
                [path, "system", "property", "list", "--format", "json"], cwd: nil, timeout: 20)
            return result.succeeded ? GuestFirewallImages.vminitReference(in: result.stdout) != nil : nil
        } catch {
            return nil
        }
    }

    /// Whether this Softnet takes the rules a `strict` VM boots with: its help names the `@host` target. nil when it
    /// cannot be asked.
    static func softnetAcceptsRules(_ path: String, shell: ShellRunning) async -> Bool? {
        do {
            let result = try await shell.run([path, "--help"], cwd: nil, timeout: 20)
            return result.succeeded ? result.stdout.contains("@host") : nil
        } catch {
            // Not being able to ask is not evidence the binary is old; a boot would still fail closed.
            return nil
        }
    }

    /// What an outside runner account needs on this Mac; nil without a served strict account.
    static func outsideRunnerPrerequisiteMissing(
        config: KinhinConfig?, agentDirectory: URL = HostRuntime.defaultAgentDir,
        served: Set<StepPairing> = StepPairings.served, isMacOSHost: Bool = HostOS.current == .macOS,
        findExecutable: @escaping @Sendable (_ name: String, _ override: String?) -> String? = {
            Paths.findExecutable(named: $0, override: $1)
        }
    ) -> String? {
        guard let config,
            config.outsideRunnerAccounts.contains(where: {
                config.outsideRunnerRefusal(account: $0, served: served, isMacOSHost: isMacOSHost) == nil
            })
        else { return nil }
        let outside = LiveOutsideRunners(agentDirectory: agentDirectory, findExecutable: findExecutable)
        if config.outsideRunnersOnDocker(served: served, isMacOSHost: isMacOSHost) {
            return outside.missingDockerPrerequisite()
        }
        return config.outsideRunnersInContainers(served: served)
            ? outside.missingContainerPrerequisite() : outside.missingAgent()
    }

    /// The `strict` accounts whose server cannot limit a runner to one job (`OneJobEnforcement`).
    static func oneJobUnenforcedAccounts(config: KinhinConfig?, directory: URL) -> [String] {
        guard let config else { return [] }
        return config.accounts.filter {
            FleetEngine.requiredMode(config: config, account: $0.name) == .strict
                && OneJobEnforcement.isUnenforced(account: $0.name, in: directory)
        }.map(\.name)
    }

    /// Whether a `strict` runner VM or task VM has to boot behind Softnet.
    private static func needsSoftnet(config: KinhinConfig, usesTart: Bool, isMacOSHost: Bool) -> Bool {
        if usesTart, config.runnerIsolationModes.contains(.strict) { return true }
        return config.tasks.contains { task in
            task.isolation == .strict && task.runMode(isMacOSHost: isMacOSHost) == .virtualMachine
                && task.runtime != .container
        }
    }

    /// The `isolation:` settings of a config, summarised for the security block.
    static func isolationPosture(
        config: KinhinConfig, usesTart: Bool = true, isMacOSHost: Bool = HostOS.current == .macOS
    )
        -> DoctorReport.SecuritySection.IsolationPosture
    {
        var overrides: [String: String] = [:]
        var unisolated: [String] = []
        if config.isolation == .off { unisolated.append("the fleet") }
        for account in config.accounts {
            guard let mode = account.isolation else { continue }
            overrides["account \(account.name)"] = mode.rawValue
            if mode == .off { unisolated.append("account \(account.name)") }
        }
        for project in config.projects {
            guard let mode = project.isolation else { continue }
            overrides["project \(project.pattern)"] = mode.rawValue
            if mode == .off { unisolated.append("project \(project.pattern)") }
        }
        for route in config.runtimes?.routes ?? [] {
            guard let mode = route.isolation else { continue }
            overrides["route \(route.pattern)"] = mode.rawValue
            if mode == .off { unisolated.append("route \(route.pattern)") }
        }
        let exposed =
            FleetEngine.effectiveRunnersPerVM(config: config) > 1 && config.runnerSandbox != true
            ? config.accounts.filter { !$0.forge.hasPerRunnerUsers }.map(\.name) : []
        return DoctorReport.SecuritySection.IsolationPosture(
            fleetMode: config.isolation?.rawValue, runnersPerVM: config.runnersPerVM,
            sharedGuestsWithoutRunnerUsers: exposed, overrides: overrides, unisolated: unisolated,
            strictNeedsSoftnet: needsSoftnet(config: config, usesTart: usesTart, isMacOSHost: isMacOSHost),
            runnerSandbox: config.runnerSandbox == true,
            runnersPerVMInForce: config.runnersPerVMInForce,
            runnersPerVMHeldBy: config.asksStrictToShare ? config.accountsHoldingStrictToOneRunner.map(\.name) : [])
    }

    /// Maps CLTState to the JSON section, carrying the shared repair lines.
    static func cltSection(from state: CLTState) -> DoctorReport.CLTSection {
        switch state {
        case .ok(let version):
            return DoctorReport.CLTSection(state: "ok", version: version, ok: true, fixCommand: nil, fixHint: nil)
        case .outdated(let version, _):
            return DoctorReport.CLTSection(
                state: "outdated", version: version, ok: false,
                fixCommand: CLTRepair.commandLine, fixHint: CLTRepair.fallbackHint
            )
        case .missing:
            return DoctorReport.CLTSection(
                state: "missing", version: nil, ok: false,
                fixCommand: CLTRepair.commandLine, fixHint: nil
            )
        case .unselected:
            return DoctorReport.CLTSection(
                state: "unselected", version: nil, ok: false,
                fixCommand: CLTRepair.commandLine, fixHint: nil
            )
        }
    }

    /// Maps TartHealth to the JSON section with the ordered repair lines.
    static func tartSection(from health: TartHealth) -> DoctorReport.TartSection {
        switch health {
        case .healthy:
            return DoctorReport.TartSection(state: "healthy", ok: true, reason: nil, repairCommands: [])
        case .missing:
            return DoctorReport.TartSection(
                state: "missing", ok: false, reason: nil,
                repairCommands: TartHealthProbe.repairs(for: .missing).map(\.commandLine)
            )
        case .killedOnLaunch:
            return DoctorReport.TartSection(
                state: "killedOnLaunch", ok: false,
                reason: "Gatekeeper blocked the un-notarized binary (openai/homebrew-tools#27)",
                repairCommands: TartHealthProbe.repairs(for: .killedOnLaunch).map(\.commandLine)
            )
        case .timedOut:
            return DoctorReport.TartSection(
                state: "timedOut", ok: false, reason: TartHealthProbe.timedOutDetail, repairCommands: [])
        case .broken(let reason):
            return DoctorReport.TartSection(
                state: "broken", ok: false, reason: reason,
                repairCommands: TartHealthProbe.repairs(for: .broken(reason)).map(\.commandLine)
            )
        }
    }

    /// The alerts section: nil unless `alerts.enabled`. A webhook is not ok when its Keychain token is missing or
    /// cannot be read: the daemon would then keep that webhook off. A read failure is reported as that, not as a
    /// missing item, so the fix it names is the right one.
    static func alertsSection(
        config: KinhinConfig?, tokenStored: (String) throws -> Bool
    ) -> DoctorReport.AlertsSection? {
        guard let alerts = config?.alerts, alerts.enabled else { return nil }
        let webhooks = alerts.webhooks.map { webhook -> DoctorReport.AlertsSection.Webhook in
            let endpoint = URL(string: webhook.url).map(AlertDelivery.redactedEndpoint)
            func status(stored: Bool?, problem: String?, fix: String?) -> DoctorReport.AlertsSection.Webhook {
                .init(
                    name: webhook.name, endpoint: endpoint, format: webhook.format.rawValue,
                    events: webhook.events.map { $0.sorted().map(\.rawValue) }, tokenStored: stored,
                    ok: problem == nil, problem: problem, fix: fix)
            }
            guard let name = webhook.headersKeychain else { return status(stored: nil, problem: nil, fix: nil) }
            do {
                if try tokenStored(name) { return status(stored: true, problem: nil, fix: nil) }
                return status(
                    stored: false, problem: "no \(KeychainTokenStore.itemNoun) '\(name)' holds the webhook's token",
                    fix: "kinhin alerts set-token \(name)")
            } catch {
                return status(
                    stored: nil,
                    problem:
                        "the \(KeychainTokenStore.itemNoun) '\(name)' could not be read: \(LogRedactor.redact(error.localizedDescription))",
                    fix: nil)
            }
        }
        return DoctorReport.AlertsSection(enabled: true, webhooks: webhooks)
    }
}
