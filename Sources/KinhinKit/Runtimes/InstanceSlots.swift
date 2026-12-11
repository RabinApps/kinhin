import Foundation

/// The limits one instance is admitted under.
struct TaskSlotLimits: Sendable {
    /// Kinhin instances (and, for the runtime asked, any other running one) this Mac holds at once (`Capacity.plan`).
    let total: Int
    /// Whether the new instance is a macOS VM, which counts against Apple's limit.
    let isMacOS: Bool
    /// The fleet's: its planner already keeps its own instances within `total`, which therefore only binds when a
    /// task holds or waits for an instance.
    var totalOnlyWithTasks = false

    /// Apple's license and the Virtualization framework allow this many macOS VMs at once.
    static let macOSVMLimit = 2
}

/// An instance that is up, or about to be.
struct TaskSlotOccupant: Sendable {
    let name: String
    let isMacOS: Bool
}

// MARK: - Admission

/// One decision for the fleet and every task, in whichever process: it is made under the ledger's lock, so no two
/// callers take the same slot. Nobody holds a slot while waiting for another and the lock is never held across a
/// suspension, so there is nothing to deadlock on. Waiters are served first come, first served: a waiter leaves a
/// ticket, and a later caller is only admitted if every earlier ticket still fits afterwards.
///
///     <state>/instances/waiting/<ticket>.json   locked while its owner waits
extension InstanceLedger {
    /// What a waiter asks for.
    struct Ticket: Codable, Sendable, Equatable {
        var name: String
        var isMacOS: Bool
        var total: Int
        var since: Date
    }

    /// The fleet's ticket names; every other ticket is a task's, named after its instance.
    static let fleetTicketPrefix = "fleet-"

    enum Blockage: Equatable, Sendable {
        case macOS(running: Int)
        case total(running: Int, limit: Int)
    }

    /// Records `entry` as this process's when it fits, and returns nil. Otherwise returns why not and, with `ticket`,
    /// keeps (or leaves) a ticket under that name, so the place in line is not lost.
    ///
    /// `listed` is what the runtime itself says is running, kinhin's or not.
    func admit(_ entry: Entry, limits: TaskSlotLimits, listed: [TaskSlotOccupant], ticket: String?) throws
        -> Blockage?
    {
        try exclusive {
            let state = try entries().live
            let tickets = try waiting()
            let fromFleet = !entry.name.hasPrefix(VMTaskExecutor.namePrefix)
            let since = tickets.first { $0.name == ticket }?.since ?? entry.since
            var taken = Self.occupants(listed: listed, leases: state)
            taken[entry.name] = nil
            var total = limits.total
            var tasksHoldOrWait = state.contains { $0.name.hasPrefix(VMTaskExecutor.namePrefix) }
            for waiter in tickets where (waiter.since, waiter.name) < (since, ticket ?? entry.name) {
                // The fleet orders its own instances itself.
                if waiter.name == ticket || (fromFleet && waiter.name.hasPrefix(Self.fleetTicketPrefix)) { continue }
                // One that Apple's limit holds back takes nothing: the limit already holds later macOS callers back.
                if waiter.isMacOS, taken.values.filter({ $0 }).count >= TaskSlotLimits.macOSVMLimit { continue }
                taken[waiter.name] = waiter.isMacOS
                total = min(total, waiter.total)
                if !waiter.name.hasPrefix(Self.fleetTicketPrefix) { tasksHoldOrWait = true }
            }
            let enforceTotal = !limits.totalOnlyWithTasks || tasksHoldOrWait
            let blockage = Self.blockage(
                of: taken, isMacOS: limits.isMacOS, total: enforceTotal ? total : Int.max)
            if let blockage {
                if let ticket {
                    try writeTicket(.init(name: ticket, isMacOS: limits.isMacOS, total: limits.total, since: since))
                }
                return blockage
            }
            try write(entry)
            if let ticket { removeTicket(ticket) }
            return nil
        }
    }

    /// Gives up places in line.
    func withdraw(_ ticket: String) {
        bestEffort("instances", "withdrawing the ticket \(ticket)") { try exclusive { removeTicket(ticket) } }
    }

    /// Gives up every fleet ticket from `index` on.
    func withdrawFleetTickets(from index: Int = 0) {
        bestEffort("instances", "withdrawing the fleet's tickets") {
            try exclusive {
                for ticket in try waiting() where ticket.name.hasPrefix(Self.fleetTicketPrefix) {
                    if Int(ticket.name.dropFirst(Self.fleetTicketPrefix.count)).map({ $0 >= index }) ?? true {
                        removeTicket(ticket.name)
                    }
                }
            }
        }
    }

    /// The oldest task still waiting, and what stands in its way (nil: nothing, it takes its slot at its next look).
    func firstWaitingTask(listed: [TaskSlotOccupant]) throws -> (Ticket, Blockage?)? {
        try exclusive {
            guard let first = try waiting().first(where: { !$0.name.hasPrefix(Self.fleetTicketPrefix) }) else {
                return nil
            }
            let taken = Self.occupants(listed: listed, leases: try entries().live)
            return (first, Self.blockage(of: taken, isMacOS: first.isMacOS, total: first.total))
        }
    }

    private static func occupants(listed: [TaskSlotOccupant], leases: [Entry]) -> [String: Bool] {
        var taken: [String: Bool] = [:]
        for occupant in listed { taken[occupant.name] = occupant.isMacOS }
        // A record says what its instance is without asking the guest.
        for lease in leases { taken[lease.name] = lease.isMacOS }
        return taken
    }

    private static func blockage(of taken: [String: Bool], isMacOS: Bool, total: Int) -> Blockage? {
        let macOS = taken.values.filter { $0 }.count
        if isMacOS, macOS >= TaskSlotLimits.macOSVMLimit { return .macOS(running: macOS) }
        return taken.count < total ? nil : .total(running: taken.count, limit: total)
    }
}
