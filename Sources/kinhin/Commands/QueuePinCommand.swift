import Foundation
import KinhinKit

/// `kinhin queue next ID` pins a queued job so the next VM starts for its runtime; `kinhin queue clear ID` unpins it.
/// Talks to the daemon. The forge owns the queue, so "next" biases which VM starts first and does not reorder the
/// forge's own queue. `ID` is the id `kinhin queue` prints, or a unique prefix of it.
enum QueuePinCommand {
    static let usage = "usage: kinhin queue next ID | kinhin queue clear ID"
    static let noDaemon = "no daemon running; pinning works through the daemon (kinhin daemon install)"

    /// `args` start with `queue`, then the subcommand, then the id.
    static func run(_ args: [String], set: Bool, backend: (any FleetServing)? = nil) async throws {
        guard let id = args.dropFirst(2).first(where: { !$0.hasPrefix("-") }) else { fail(usage, exit: .usage) }
        guard let backend = await attach(backend) else { fail(noDaemon, exit: .runtime) }
        do {
            if set { try await backend.pinQueuedJob(id: id) } else { try await backend.unpinQueuedJob(id: id) }
        } catch {
            let message = error.localizedDescription
            // An id that names no queued job is the caller's mistake; anything else is the daemon's answer.
            // In process the error is typed; through the daemon's socket only its text arrives.
            let unknown: Bool
            if let engine = error as? EngineError, case .unknownQueuedJob = engine {
                unknown = true
            } else {
                unknown = message.contains("no queued job")
            }
            fail(message, exit: unknown ? .usage : .runtime)
        }
        print(
            set
                ? "pinned \(id): the next VM starts for its runtime. The forge still picks which job a runner takes."
                : "cleared the pin on \(id)")
    }

    private static func attach(_ injected: (any FleetServing)?) async -> (any FleetServing)? {
        if let injected { return injected }
        return await FleetBackend.attachToDaemon()
    }
}
