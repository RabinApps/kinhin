import Foundation
import KinhinKit

/// Where the Telemetry card's numbers come from.
enum TelemetryReading: Equatable {
    /// A daemon runs the fleet and exports for it; the app asked it over RPC.
    case daemon(TelemetryStatus)
    /// A daemon runs the fleet but would not say (it stopped mid-poll, or predates the `telemetry_status` call).
    case daemonUnreachable(String)
    /// No fleet runs here, so nothing exports.
    case noFleet
}

@MainActor
extension FleetController {
    /// The daemon's telemetry pipeline status. The app never exports itself; with no daemon nothing is running.
    func readTelemetry() async -> TelemetryReading {
        guard case .daemon? = backend else { return .noFleet }
        let ask = environment.daemonTelemetryStatus
        // The RPC is a blocking socket call.
        let answer = await Task.detached { Result { try ask() } }.value
        switch answer {
        case .success(let status): return .daemon(status)
        case .failure(let error): return .daemonUnreachable(error.localizedDescription)
        }
    }
}
