import Foundation
import KinhinKit

/// How finding the daemon at launch ended.
enum FleetConnection: Equatable {
    case attached
    /// The guided setup has something left to ask.
    case needsSetup
    /// Setup is complete but no daemon answers; `problems` says why.
    case unavailable
}

@MainActor
extension FleetController {
    /// How many 200 ms attach attempts wait for a daemon that is starting (one minute): it verifies every forge
    /// before it binds its socket.
    static let startingDaemonAttachRetries = 300

    /// Carries the old preference into config.yaml, once: with no daemon installed or running and the preference
    /// not on, `autostart: false`, so installing the daemon starts no VMs the user never asked for. False when the
    /// key couldn't be written, and the daemon must not be installed.
    func migrateAutoStart(in defaults: UserDefaults) async -> Bool {
        guard !defaults.bool(forKey: AppPreferences.autoStartMigratedKey) else { return true }
        let create = environment.createConfig
        _ = await Task.detached { create() }.value
        let daemon = await environment.attachDaemon(0)
        if daemon == nil, !environment.isDaemonInstalled(), !AppPreferences.autoStartFleet(in: defaults) {
            let url = environment.configURL
            let setting: Bool?
            do {
                setting = try GeneralConfigEditor.autostartSetting(at: url)
            } catch {
                // Unreadable: launch reports it and installs nothing; try again next time.
                return true
            }
            if setting == nil {
                do {
                    try GeneralConfigEditor.apply(.autostart(false), to: url)
                } catch {
                    Log.warn("app", "could not write autostart to config.yaml: \(error.localizedDescription)")
                    setProblem(.launch, ConfigNotAppliedError(reason: error.localizedDescription).localizedDescription)
                    return false
                }
            }
        }
        defaults.set(true, forKey: AppPreferences.autoStartMigratedKey)
        return true
    }

    /// Attaches to the running daemon, or installs it once setup is complete. `installs` false only attaches.
    func connectDaemon(installs: Bool = true, daemonRestarted: Bool = false) async -> FleetConnection {
        let environment = environment
        // These probes read files: off the main actor.
        let create = environment.createConfig
        if await Task.detached(operation: { create() }).value {
            Log.info("app", "first run: wrote a starter config")
        }
        var daemon = await environment.attachDaemon(0)
        // One just restarted, or whose LaunchAgent job runs without answering (the app was reopened mid-start), is
        // still coming up: wait for it instead of installing over it.
        var starting = false
        if daemon == nil {
            starting = daemonRestarted ? true : await environment.daemonAgentJobIsRunning()
            if starting { daemon = await environment.attachDaemon(Self.startingDaemonAttachRetries) }
        }
        let url = environment.configURL
        let loaded = await Task.detached { AppDelegate.loadLaunchConfig(at: url) }.value
        if let daemon {
            service = daemon
            setProblem(.launch, nil)
            setProblem(.daemon, nil)
            Log.info("app", "attached to the daemon")
            // A daemon outlives a config reset: a template config still needs the guided setup.
            if case .success(let config?) = loaded, !ConfigLoader.hasAnyForge(config) { return .needsSetup }
            return .attached
        }
        if starting {
            Log.warn("app", "the daemon is still starting and isn't answering")
            service = environment.makeDaemonBackend()
            setProblem(
                .daemon,
                String(
                    localized: "The background daemon is still starting. Reopen kinhin in a minute.",
                    bundle: .l10n, comment: "Status line when the daemon hasn't answered after a wait"))
            return .unavailable
        }
        let config: KinhinConfig?
        switch loaded {
        case .success(let value):
            config = value
            setProblem(.launch, nil)
        case .failure(let error):
            // Said under the status line, so it doesn't look like "nothing configured yet".
            Log.warn("app", "config.yaml can't be read at launch: \(error.localizedDescription)")
            setProblem(.launch, StatusLine.unreadableConfig(error).text)
            return .needsSetup
        }
        guard let config, await canRunFleet(config) else { return .needsSetup }
        guard installs else { return .unavailable }
        return await installDaemon()
    }

    /// Whether the config names a forge with a stored token and runners this Mac can run.
    private func canRunFleet(_ config: KinhinConfig) async -> Bool {
        guard ConfigLoader.hasAnyForge(config) else { return false }
        let token = environment.engineToken
        let canRun = environment.canRunOnThisHost
        // Detached: the Keychain read blocks until the user answers a prompt.
        return await Task.detached {
            do {
                guard try token(config) != nil else { return false }
            } catch {
                Log.error("app", "could not read the forge token at launch: \(error.localizedDescription)")
                return false
            }
            return canRun(config)
        }.value
    }

    private func installDaemon() async -> FleetConnection {
        // With or without success the app is now a daemon client: it reads "not responding" and adopts one later.
        func unavailable(_ message: String) -> FleetConnection {
            service = environment.makeDaemonBackend()
            setProblem(.daemon, message)
            return .unavailable
        }
        guard let cli = environment.installableCLI() else {
            return unavailable(
                String(
                    localized:
                        "This build of kinhin can't install the background daemon. Run `kinhin daemon` in Terminal to start it.",
                    bundle: .l10n,
                    comment: "Status line in a debug or unbundled build; the backticked command stays verbatim"))
        }
        guard !environment.isOnReadOnlyVolume(cli) else {
            return unavailable(
                String(
                    localized:
                        "kinhin couldn't start its background daemon: move kinhin to your Applications folder, then reopen it.",
                    bundle: .l10n, comment: "Status line when the app runs from a disk image"))
        }
        do {
            let result = try await environment.shell.run([cli.path, "daemon", "install"], cwd: nil, timeout: 90)
            guard result.succeeded else {
                let line = result.stderr.split(separator: "\n").last.map(String.init)
                return unavailable(
                    Self.daemonFailure(
                        line
                            ?? String(
                                localized: "`kinhin daemon install` failed", bundle: .l10n,
                                comment: "Settings → App daemon error; the backticked command stays verbatim")))
            }
        } catch {
            return unavailable(Self.daemonFailure(error.localizedDescription))
        }
        guard let daemon = await environment.attachDaemon(Self.startingDaemonAttachRetries) else {
            return unavailable(
                Self.daemonFailure(
                    environment.daemonLastError()
                        ?? String(
                            localized: "it isn't answering", bundle: .l10n,
                            comment: "Why the background daemon couldn't be used")))
        }
        service = daemon
        setProblem(.daemon, nil)
        Log.info("app", "installed the daemon and attached to it")
        return .attached
    }

    private static func daemonFailure(_ reason: String) -> String {
        String(
            localized: "kinhin couldn't start its background daemon: \(reason)", bundle: .l10n,
            comment: "Status line when installing the daemon fails; %@ is the reason")
    }
}
