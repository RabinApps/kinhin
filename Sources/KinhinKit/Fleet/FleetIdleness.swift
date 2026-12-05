import Foundation

/// Whether the fleet has nothing running or waiting, which is the only time the idle reclaim may delete
/// instances. Pure, so the rule is unit-tested without an engine.
enum FleetIdleness {
    /// Idle when no runner holds a job, no spawn is still in flight, and the forge queue is known and empty.
    /// An unknown queue (nil) is not idle: a failed read must never look like an empty queue.
    static func isIdle(phases: [VMPhase], queuedJobs: Int?) -> Bool {
        guard let queuedJobs, queuedJobs == 0 else { return false }
        let inFlight: Set<VMPhase> = [.busy, .cloning, .booting, .registering]
        return !phases.contains(where: inFlight.contains)
    }
}
