import Foundation
import KinhinKit

/// What an in-process engine is doing that quitting would destroy: quitting deletes its VMs.
struct RelaunchBlockers: Equatable {
    var jobs: Int
    /// Instances still starting: about to take a queued job.
    var starting: Int

    init(jobs: Int = 0, starting: Int = 0) {
        self.jobs = jobs
        self.starting = starting
    }

    init(records: [VMRecord]) {
        // A persistent runner stays ready while it works, so attributed jobs count in any phase. A many-to-one VM
        // runs several; a busy one the forge hasn't attributed still counts as one.
        jobs = records.reduce(0) { $0 + max($1.phase == .busy ? 1 : 0, $1.runningJobs?.count ?? 0) }
        starting = records.filter { [.cloning, .booting, .registering].contains($0.phase) }.count
    }

    var isEmpty: Bool { jobs == 0 && starting == 0 }
}

/// The calls the wait makes on the in-process engine; tests supply their own.
protocol DrainingFleet: AnyObject, Sendable {
    func setDraining(_ value: Bool) async
    func status(includeUsage: Bool) async -> FleetStatus
    func runningJobCount() async -> Int?
}

extension FleetEngine: DrainingFleet {}

/// An update whose relaunch is held back.
struct UpdateWait: Equatable {
    var version: String
    /// nil while it is only confirming that nothing is running.
    var blockers: RelaunchBlockers?
}
