import Foundation
import KinhinKit

/// `kinhin daemon restart`, and the note that says one is due.
extension RunCommands {
    static func restartDaemon(force: Bool) async throws {
        guard Daemon.agentPlistURL != nil else {
            fail("no daemon is installed — run `kinhin daemon install`", exit: .needsAttention)
        }
        let timeout: Duration? = force ? nil : .seconds(600)
        let restart = Task<String?, Error> { try await Daemon.restart(drainTimeout: timeout) }
        // A closed terminal or a `kill` must lift the drain as Ctrl-C does, not leave the daemon starting nothing.
        let sources = [SIGHUP, SIGTERM].map { InterruptBridge.install(on: $0, cancel: { restart.cancel() }) }
        defer { sources.forEach { $0?.cancel() } }
        let version: String?
        do {
            version = try await withTaskCancellationHandler {
                try await restart.value
            } onCancel: {
                restart.cancel()
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            fail(error)
        }
        print(version.map { "daemon restarted (version \($0))" } ?? "daemon restarted")
    }

    static func warnIfDaemonDiffers() async {
        do {
            let ping = try await RPCClient().perform { try $0.ping() }
            if let note = Daemon.versionMismatchNote(runningVersion: ping.version) { warn(note) }
        } catch {
            Log.debug("status", "could not ask the daemon its version: \(error.localizedDescription)")
        }
    }
}
