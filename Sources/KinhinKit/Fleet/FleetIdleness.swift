import Foundation

/// Whether the fleet has nothing running or waiting, which is the only time the idle reclaim may delete
/// instances. Pure, so the rule is unit-tested without an engine.
enum FleetIdleness {
    /// Idle when no runner holds a job, no spawn or teardown is still in flight, and the forge queue is known and
    /// empty. `phases` leaves out a `.deleting` record whose teardown failed: it may stay stuck, and must not keep
    /// the fleet from ever being idle (see `FleetEngine.fleetIsIdle`).
    /// An unknown queue (nil) is not idle: a failed read must never look like an empty queue. `runningJobs` counts
    /// the jobs the forge says are executing on an instance: a persistent runner keeps its record `.ready` while it
    /// works, so its phase alone does not show the job.
    static func isIdle(phases: [VMPhase], queuedJobs: Int?, runningJobs: Int = 0) -> Bool {
        guard let queuedJobs, queuedJobs == 0, runningJobs == 0 else { return false }
        let inFlight: Set<VMPhase> = [.busy, .cloning, .booting, .registering, .deleting]
        return !phases.contains(where: inFlight.contains)
    }
}
