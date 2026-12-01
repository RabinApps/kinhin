import Foundation
import KinhinKit

/// `kinhin queue next ID` pins a queued job so the next VM starts for its runtime; `kinhin queue clear ID` unpins it.
/// Talks to the daemon. The forge owns the queue, so "next" biases which VM starts first and does not reorder the
/// forge's own queue. `ID` is the id `kinhin queue` prints, or a unique prefix of it.
enum QueuePinCommand {
    static let usage = "usage: kinhin queue next ID [--at N] | kinhin queue clear ID"
    static let noDaemon = "no daemon running; pinning works through the daemon (kinhin daemon install)"

    /// `args` start with `queue`, then the subcommand, then the id.
    static func run(_ args: [String], set: Bool, backend: (any FleetServing)? = nil) async throws {
        var rest = Array(args.dropFirst(2))
        var place: Int?
        if let at = rest.firstIndex(of: "--at") {
            // 1-based among the pinned jobs, as the list shows them (▲1, ▲2, …).
            guard set, at + 1 < rest.count, let n = Int(rest[at + 1]), n >= 1 else { fail(usage, exit: .usage) }
            place = n - 1
            rest.removeSubrange(at...(at + 1))
        }
        guard let id = rest.first(where: { !$0.hasPrefix("-") }) else { fail(usage, exit: .usage) }
        guard let backend = await attach(backend) else { fail(noDaemon, exit: .runtime) }
        do {
            if set {
                try await backend.pinQueuedJob(id: id, at: place)
            } else {
                try await backend.unpinQueuedJob(id: id)
            }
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
                ? "pinned \(id)\(place.map { " at place \($0 + 1)" } ?? ""): its runtime gets priority for the next VM "
                    + "when it can take one, pinned jobs in order. The forge still picks which job a runner takes."
                : "cleared the pin on \(id)")
    }

    private static func attach(_ injected: (any FleetServing)?) async -> (any FleetServing)? {
        if let injected { return injected }
        return await FleetBackend.attachToDaemon()
    }
}
