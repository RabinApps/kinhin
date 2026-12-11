import Foundation
import KinhinKit

/// The background daemon runs another version than this app, and what can be done about it.
struct DaemonMismatch: Equatable {
    enum Action: Equatable {
        /// The LaunchAgent runs this app's CLI: restarting it is enough.
        case restart
        /// The LaunchAgent runs another copy: point it at this app's.
        case repoint
    }

    /// nil from a daemon older than version reporting.
    var runningVersion: String?
    var appVersion: String
    /// nil when there is no LaunchAgent, or this app has no CLI it may point one at.
    var action: Action?

    /// nil when the versions match.
    static func detect(
        runningVersion: String?, appVersion: String, agentBinary: String?, bundledCLI: URL?,
        isReadOnly: (URL) -> Bool
    ) -> DaemonMismatch? {
        guard runningVersion != appVersion else { return nil }
        var action: Action?
        if let agentBinary, !agentBinary.isEmpty, let bundledCLI, !isReadOnly(bundledCLI) {
            let same =
                Daemon.launchAgentBinary(argv0: agentBinary) == Daemon.launchAgentBinary(argv0: bundledCLI.path)
            action = same ? .restart : .repoint
        }
        return DaemonMismatch(runningVersion: runningVersion, appVersion: appVersion, action: action)
    }

    var message: String {
        guard let runningVersion else {
            return String(
                localized: "The background daemon runs an older build than this app (\(appVersion)).", bundle: .l10n,
                comment: "Warning that the daemon is out of date; %@ is the app's version")
        }
        return String(
            localized: "The background daemon runs \(runningVersion), this app is \(appVersion).", bundle: .l10n,
            comment: "Warning that the daemon and the app differ; the daemon's version, then the app's")
    }
}

/// Where the "Restart daemon" / "Use this app's copy" action stands.
enum DaemonRestartState: Equatable {
    case idle
    case restarting
    case failed(String)
}

/// Runs `kinhin daemon install` where `Daemon.restart` would restart the agent, so repointing gets the same drain and
/// keeps pause and stop.
struct RepointShell: ShellRunning {
    var cli: String
    var base: ShellRunning = Shell()

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        try await base.run([cli, "daemon", "install"], cwd: cwd, timeout: timeout)
    }
}

extension FleetController {
    /// Compares the attached daemon's version with this app's. Called after each successful poll of a daemon.
    func checkDaemonVersion(_ client: RPCClient) async {
        let reply: PingReply
        do {
            reply = try await environment.daemonPing(client)
        } catch {
            // No answer says nothing about the version; the poll reports an unreachable daemon.
            return
        }
        let mismatch = DaemonMismatch.detect(
            runningVersion: reply.version, appVersion: kinhinVersion.current,
            agentBinary: environment.daemonAgentBinary(), bundledCLI: environment.bundledCLI(),
            isReadOnly: BundledCLI.isOnReadOnlyVolume)
        setDaemonMismatch(mismatch)
    }

    func setDaemonMismatch(_ mismatch: DaemonMismatch?) {
        if daemonMismatch != mismatch { daemonMismatch = mismatch }
    }

    /// The notice's button. Drains first (instances still starting), then restarts or repoints.
    func fixDaemonMismatch() async {
        guard daemonRestart != .restarting, let action = daemonMismatch?.action else { return }
        daemonRestart = .restarting
        do {
            switch action {
            case .restart:
                try await environment.restartDaemon()
            case .repoint:
                guard let cli = environment.bundledCLI() else {
                    daemonRestart = .idle
                    return
                }
                try await environment.repointDaemon(cli.path)
            }
            daemonRestart = .idle
            // The next poll that reaches the new daemon compares again.
            setDaemonMismatch(nil)
        } catch {
            Log.error("app", "could not restart the daemon: \(error.localizedDescription)")
            daemonRestart = .failed(error.localizedDescription)
        }
        await refresh()
    }
}
