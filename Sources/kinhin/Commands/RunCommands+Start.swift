import Foundation
import KinhinKit

/// The half of `kinhin start` that talks to a daemon, and the rule for "it did not start".
extension RunCommands {
    /// Starts a running daemon's fleet and returns the line the CLI prints. A fleet that already runs is left alone.
    static func startFleet(on backend: any FleetServing) async throws -> String {
        do {
            let before = try await backend.status(includeUsage: false)
            if before.running {
                return "the daemon's fleet is already running" + (before.paused ? pausedHint : "")
            }
            try await backend.start()
            // The daemon answers ok to a start its engine then refused (a bad token, say): only the status tells.
            let after = try await backend.status(includeUsage: false)
            if let failure = startFailure(after) { throw failure }
            return "daemon fleet started" + (after.paused ? pausedHint : " (`kinhin stop` stops it)")
        } catch RPCError.rejected(let why) {
            throw ControlFailure(why)
        }
    }

    private static let pausedHint = ", but paused; `kinhin resume` lets it scale"

    /// Why a fleet that was just started is not running; nil when it is.
    static func startFailure(_ status: FleetStatus) -> ControlFailure? {
        guard !status.running else { return nil }
        guard let why = status.alerts?.first(where: { $0.source == "startup" })?.message else {
            return ControlFailure("the fleet did not start; `kinhin logs` may say why")
        }
        return ControlFailure("the fleet did not start: \(why)")
    }
}
