import Foundation
import KinhinKit

extension FleetController {
    /// Everything `FleetController` reaches outside the process for: the
    /// Keychain, the host probes, a daemon ping, engine construction and the
    /// config file. Production defaults hit the real thing; tests replace the
    /// fields they care about. The blocking seams (Keychain, a daemon ping,
    /// host probes) are `@Sendable` so the controller runs them off the main
    /// actor.
    struct Environment {
        /// The engine token for a config (the Keychain, or env in debug builds).
        var engineToken: @Sendable (KinhinConfig) throws -> String? = {
            try ConfigLoader.engineToken(for: $0)
        }
        /// Writes the starter config on first run.
        var createConfig: @Sendable () -> Bool = { ConfigLoader.createIfMissing() }
        /// Whether this Mac can run the config's runners (tart, or a Linux runtime).
        var canRunOnThisHost: @Sendable (KinhinConfig) -> Bool = { $0.canRunOnThisHost() }
        /// Restarts a daemon left running by the previous build.
        var restartStaleDaemon: () async throws -> Bool = { try await Daemon.restartIfStale() }
        /// The running daemon; nil when none answers within the retries (200 ms apart).
        var attachDaemon: (Int) async -> (any FleetServing)? = { retries in
            await FleetBackend.attachToDaemon(retryCount: retries)
        }
        /// Whether the LaunchAgent has a process, which may still be starting.
        var daemonAgentJobIsRunning: () async -> Bool = { await Daemon.agentJobIsRunning() }
        /// The CLI the app may install as the daemon; nil for a debug or unbundled build.
        var installableCLI: () -> URL? = {
            #if DEBUG
                nil
            #else
                BundledCLI.url
            #endif
        }
        var isOnReadOnlyVolume: (URL) -> Bool = BundledCLI.isOnReadOnlyVolume
        /// Runs `kinhin daemon install`.
        var shell: ShellRunning = Shell()
        /// Whether the daemon LaunchAgent is installed.
        var isDaemonInstalled: () -> Bool = { Daemon.agentPlistURL != nil }
        /// Why a daemon that did not come up exited.
        var daemonLastError: () -> String? = { Daemon.lastLoggedError() }
        /// Whether a daemon is serving this Mac. Checked only while the app has no backend of its own.
        var daemonProbe: @Sendable () -> Bool = { RPCClient.isDaemonAlive() }
        /// How to talk to a daemon that has started since launch.
        var makeDaemonBackend: () -> any FleetServing = { FleetBackend.daemon(RPCClient()) }
        /// The config file edits are read from (tests point this at a scratch file).
        var configURL: URL = Paths.config
        /// What the daemon's exporters are doing (a blocking socket call: run off the main actor).
        var daemonTelemetryStatus: @Sendable () throws -> TelemetryStatus = { try RPCClient().telemetryStatus() }
        /// The attached daemon's version.
        var daemonPing: @Sendable (RPCClient) async throws -> PingReply = { client in
            try await client.perform { try $0.ping() }
        }
        /// The binary the installed LaunchAgent runs.
        var daemonAgentBinary: () -> String? = { Daemon.plistBinaryPath }
        var bundledCLI: () -> URL? = { BundledCLI.url }
        /// The app waits on neither of these for jobs: the daemon's VMs survive the restart.
        var restartDaemon: @Sendable () async throws -> Void = {
            try await Daemon.restart(drainTimeout: .seconds(120))
        }
        var repointDaemon: @Sendable (String) async throws -> Void = { cli in
            try await Daemon.restart(drainTimeout: .seconds(120), shell: RepointShell(cli: cli))
        }
    }
}
