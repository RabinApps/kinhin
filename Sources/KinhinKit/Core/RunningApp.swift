import Foundation

/// Whether a running `kinhin.app` may be hosting the fleet engine itself, in which case quitting or replacing it
/// deletes its VMs and running jobs. `scripts/install.sh` applies the same rule (`app_may_own_engine`).
enum RunningApp {
    /// False when the app at `app` is not running, or when another live process is seen to hold the engine lock (the
    /// daemon, `kinhin start`). Anything unclear is true.
    static func mayOwnEngine(
        app: String, lock: URL = DaemonLock.defaultURL, shell: ShellRunning = Shell()
    ) async -> Bool {
        do {
            let listed = try await shell.run(["/bin/ps", "-axww", "-o", "pid=,command="], cwd: nil, timeout: 30)
            guard listed.succeeded else { return true }
            let pids = pids(of: app, in: listed.stdout)
            guard !pids.isEmpty else { return false }
            // lsof exits 1 when it finds nothing, so only its output counts.
            let open = try await shell.run(
                ["/usr/sbin/lsof", "-a", "-p", pids.joined(separator: ","), "-Fn"], cwd: nil, timeout: 30)
            // The app holding any engine lock, wherever its support folder is.
            if open.stdout.split(separator: "\n").contains(where: { $0.hasSuffix("/daemon.lock") }) { return true }
            // No readable lock file names no owner.
            let recorded = (try? String(contentsOf: lock, encoding: .utf8)) ?? ""
            let owner = recorded.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Int32(owner) != nil, !pids.contains(owner) else { return true }
            let holders = try await shell.run(["/usr/sbin/lsof", "-t", "--", lock.path], cwd: nil, timeout: 30)
            return !holders.stdout.split(whereSeparator: \.isWhitespace).contains { $0 == owner }
        } catch {
            Log.warn("update", "could not tell whether the app runs the fleet: \(error.localizedDescription)")
            return true
        }
    }

    /// The processes running the app itself, not the CLI or daemon in its Resources, from `ps -o pid=,command=`.
    static func pids(of app: String, in listing: String) -> [String] {
        // A process reports its path with symlinks resolved, or as it was launched.
        let folders = [app, URL(fileURLWithPath: app).resolvingSymlinksInPath().path].map { $0 + "/Contents/MacOS/" }
        return listing.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2 else { return nil }
            let command = parts[1].drop { $0 == " " }
            return folders.contains { command.hasPrefix($0) } ? String(parts[0]) : nil
        }
    }
}
