import Foundation

/// The limits one task instance is admitted under.
struct TaskSlotLimits: Sendable {
    /// Instances of the runtime this Mac holds at once (`Capacity.plan`), the fleet's own included.
    let total: Int
    /// Whether the new instance is a macOS VM, which counts against Apple's limit.
    let isMacOS: Bool

    /// Apple's license and the Virtualization framework allow this many macOS VMs at once.
    static let macOSVMLimit = 2
}

/// An instance that is up, or about to be.
struct TaskSlotOccupant: Sendable {
    let name: String
    let isMacOS: Bool
}

enum TaskSlotError: LocalizedError, Equatable {
    case timedOut(String)

    var errorDescription: String? {
        switch self {
        case .timedOut(let why): return "no free instance slot: \(why)"
        }
    }
}

/// Admits task VMs and containers one at a time, so two tasks cannot both take the last slot. What already runs comes
/// from the runtime's own listing (the fleet's instances included); a slot reserved here also counts until released,
/// which covers the time between admission and the instance showing up in that listing.
actor TaskInstanceSlots {
    static let shared = TaskInstanceSlots()

    /// Where each admitted instance is recorded for as long as its owner lives (and found after it died).
    let ledger: InstanceLedger
    private var reserved: [String: Bool] = [:]  // name -> is macOS

    init(ledger: InstanceLedger = .shared) {
        self.ledger = ledger
    }

    /// Waits until `name` fits, then reserves it. Throws `TaskSlotError` after `timeout`, `CancellationError` when
    /// cancelled, and whatever `running` throws: a failed listing never reads as an empty Mac.
    func acquire(
        _ name: String, runtime: RuntimeID, limits: TaskSlotLimits, timeout: TimeInterval, pollInterval: Duration,
        running: @Sendable () async throws -> [TaskSlotOccupant]
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            try Task.checkCancellation()
            let listed = try await running()
            // No suspension from here to the reservation, so concurrent callers see it.
            var taken = reserved
            for occupant in listed { taken[occupant.name] = occupant.isMacOS }
            taken[name] = nil
            let macOS = taken.values.filter { $0 }.count
            let macOSFull = limits.isMacOS && macOS >= TaskSlotLimits.macOSVMLimit
            if !macOSFull, taken.count < limits.total {
                // Before the instance exists: whenever this process dies, there is a record of it.
                try ledger.hold(.init(name: name, runtime: runtime, isMacOS: limits.isMacOS, since: Date()))
                reserved[name] = limits.isMacOS
                return
            }
            guard Date() < deadline else {
                throw TaskSlotError.timedOut(
                    macOSFull
                        ? "\(macOS) macOS VMs are running and macOS allows \(TaskSlotLimits.macOSVMLimit)"
                        : "\(taken.count) instances are running and this Mac fits \(limits.total)")
            }
            try await Task.sleep(for: pollInterval)
        }
    }

    /// `instanceMayRemain` keeps the record, so a later sweep deletes what teardown could not.
    func release(_ name: String, instanceMayRemain: Bool = false) {
        reserved[name] = nil
        ledger.release(name, keepRecord: instanceMayRemain)
    }
}
