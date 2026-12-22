import Foundation

enum TaskSlotError: LocalizedError, Equatable {
    case timedOut(String)

    var errorDescription: String? {
        switch self {
        case .timedOut(let why): return "no free instance slot: \(why)"
        }
    }
}

/// A task's wait for its instance's slot (`InstanceLedger.admit`).
struct TaskInstanceSlots: Sendable {
    static let shared = TaskInstanceSlots()

    /// Where each admitted instance is recorded for as long as its owner lives (and found after it died).
    let ledger: InstanceLedger

    init(ledger: InstanceLedger = .shared) {
        self.ledger = ledger
    }

    /// Waits until `name` fits, then records it. Throws `TaskSlotError` after `timeout`, `CancellationError` when
    /// cancelled, and whatever `running` throws: a failed listing never reads as an empty Mac.
    func acquire(
        _ name: String, runtime: RuntimeID, limits: TaskSlotLimits, timeout: TimeInterval, pollInterval: Duration,
        running: @Sendable () async throws -> [TaskSlotOccupant]
    ) async throws {
        let since = Date()
        let deadline = since.addingTimeInterval(timeout)
        do {
            while true {
                try Task.checkCancellation()
                let listed = try await running()
                // Recorded before the instance exists: whenever this process dies, there is a record of it.
                let entry = InstanceLedger.Entry(name: name, runtime: runtime, isMacOS: limits.isMacOS, since: since)
                guard let blockage = try ledger.admit(entry, limits: limits, listed: listed, ticket: name) else {
                    return
                }
                guard Date() < deadline else { throw TaskSlotError.timedOut(Self.explanation(of: blockage)) }
                try await Task.sleep(for: pollInterval)
            }
        } catch {
            ledger.withdraw(name)
            throw error
        }
    }

    /// `instanceMayRemain` keeps the record, so a later sweep deletes what teardown could not.
    func release(_ name: String, instanceMayRemain: Bool = false) {
        ledger.release(name, keepRecord: instanceMayRemain)
    }

    static func explanation(of blockage: InstanceLedger.Blockage) -> String {
        switch blockage {
        case .macOS(let running):
            return "\(running) macOS VMs are running or about to and macOS allows \(TaskSlotLimits.macOSVMLimit)"
        case .total(let running, let limit):
            return "\(running) instances are running or about to and this \(HostPlatform.noun) fits \(limit)"
        }
    }
}
