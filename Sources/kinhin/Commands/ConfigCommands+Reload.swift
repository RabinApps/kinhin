import Foundation
import KinhinKit

extension ConfigCommands {
    /// What `config reload` asks the daemon. Tests hand in their own.
    struct ReloadDaemon {
        var isAlive: () -> Bool = { RPCClient.isDaemonAlive() }
        var status: () throws -> FleetStatus = { try RPCClient().status(includeUsage: false) }
        var reload: () throws -> Void = { try RPCClient().reloadConfig() }
    }

    /// `kinhin config reload [--yes]`: validates the config, then asks the running daemon to re-read it. The daemon
    /// applies telemetry and routing edits in place and rebuilds its engine (keeping instances) for anything else; a
    /// daemon that rejects the file keeps serving on its current config. While the fleet runs, it asks first and says
    /// afterwards what still runs.
    static func reload(
        _ args: [String], configURL: URL = Paths.config, host: HostFacts = .current(),
        daemon: ReloadDaemon = ReloadDaemon(),
        interactive: Bool = isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1,
        answer: () -> String? = { readLine() }, output: (String) -> Void = { print($0) }
    ) throws {
        _ = try validated(configURL: configURL, host: host)
        guard daemon.isAlive() else {
            throw CLIError(
                "no daemon is running: the config is read when it starts (kinhin daemon install)", exit: .general)
        }
        let before = try daemon.status()
        if before.running, !args.contains("--yes") {
            guard interactive else {
                throw CLIError(
                    "the fleet is running (\(atWork(before))); add --yes to reload without a question", exit: .usage)
            }
            output("The fleet is running: \(atWork(before)). They go on.")
            output("Reload the config now? [y/N]")
            let reply = answer()?.trimmingCharacters(in: .whitespaces).lowercased()
            guard reply == "y" || reply == "yes" else {
                output("cancelled — the config in use did not change")
                return
            }
        }
        try daemon.reload()
        let after: FleetStatus
        do {
            after = try daemon.status()
        } catch {
            // The reload itself worked.
            output("daemon reloaded the config; could not read the fleet's status: \(error.localizedDescription)")
            return
        }
        output(
            after.running
                ? "daemon reloaded the config; the fleet is still running: \(atWork(after))"
                : "daemon reloaded the config; the fleet is not running")
    }

    /// How much the fleet of `status` has going on: "2 instances, 1 with a job". A classic runner's record stays
    /// `ready` while it works, so its running jobs count too.
    private static func atWork(_ status: FleetStatus) -> String {
        let active = status.records.filter(\.phase.isActive)
        let busy = active.count { $0.phase == .busy || $0.job != nil || $0.runningJobs?.isEmpty == false }
        return "\(active.count) instance\(active.count == 1 ? "" : "s"), \(busy) with a job"
    }
}
