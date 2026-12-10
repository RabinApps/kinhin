import Foundation
import Synchronization

/// Which kinhin processes of this support directory own which instances, kept as one file per instance that its owner
/// holds an exclusive `flock` on. The kernel drops the lock when the process dies, however it dies, so "locked" is
/// exactly "the owner is alive": no process ids, which are reused, and no heartbeats.
///
///     <state>/instances/ledger.lock         held for the length of one read-and-write of the files below
///     <state>/instances/leases/<name>.json  one instance; locked while its owner lives
///
/// The fleet and every task are admitted here too (`InstanceSlots.swift`).
///
/// A file whose lock is free is what a dead process left: the record of an instance kinhin created and may still have
/// to delete. kinhin deletes only instances it has such a record for.
final class InstanceLedger: Sendable {
    struct Entry: Codable, Sendable, Equatable {
        var name: String
        var runtime: RuntimeID
        /// Whether it is a macOS VM, which counts against Apple's limit.
        var isMacOS: Bool
        var since: Date
    }

    static let shared = InstanceLedger(
        directory: Paths.stateDirectory.appendingPathComponent("instances", isDirectory: true))

    let directory: URL
    /// Open descriptors of the files this process holds locked, by path.
    private let held = Mutex<[String: Int32]>([:])

    init(directory: URL) {
        self.directory = directory
    }

    deinit {
        // Closing releases the locks, as the end of the process would.
        for descriptor in held.withLock({ $0.values.map { $0 } }) { close(descriptor) }
    }

    // MARK: - Leases

    /// Records `entry` as this process's, replacing what it already held under that name.
    func hold(_ entry: Entry) throws {
        try exclusive { try write(entry) }
    }

    /// Lets go of `name`. With `keepRecord` the file stays, unlocked, so a later sweep tries again: for an instance
    /// that may still exist.
    func release(_ name: String, keepRecord: Bool = false) {
        guard let descriptor = held.withLock({ $0.removeValue(forKey: file(name).path) }) else { return }
        if !keepRecord {
            bestEffort("instances", "removing the lease of \(name)") {
                try exclusive { try FileManager.default.removeItem(at: file(name)) }
            }
        }
        close(descriptor)
    }

    /// The entries whose owner is alive, this process included.
    func live() throws -> [Entry] {
        try exclusive { try entries().live }
    }

    /// Takes over every record a dead process left that `matching` accepts, so only this caller acts on each. The
    /// caller must `release` every one of them.
    func takeOverDead(matching: (Entry) -> Bool) throws -> [Entry] {
        try exclusive {
            var taken: [Entry] = []
            for entry in try entries().dead where matching(entry) {
                try write(entry)
                taken.append(entry)
            }
            return taken
        }
    }

    /// The names this process holds a lease on.
    func heldNames() -> [String] {
        let prefix = leases.path + "/"
        return held.withLock { held in
            held.keys.filter { $0.hasPrefix(prefix) }.map {
                String($0.dropFirst(prefix.count).dropLast(".json".count))
            }
        }
    }

    // MARK: - Files

    private var tickets: URL { directory.appendingPathComponent("waiting", isDirectory: true) }

    private var leases: URL { directory.appendingPathComponent("leases", isDirectory: true) }

    private func file(_ name: String) -> URL { leases.appendingPathComponent("\(name).json") }

    func exclusive<Value>(_ body: () throws -> Value) throws -> Value {
        try Paths.createPrivateDirectory(leases)
        try Paths.createPrivateDirectory(tickets)
        let lock = try FileLock(url: directory.appendingPathComponent("ledger.lock"), wait: true)
        return try withExtendedLifetime(lock) { try body() }
    }

    /// Writes `entry` and keeps its file locked. Only under `exclusive`.
    func write(_ entry: Entry) throws {
        try write(entry, to: file(entry.name))
    }

    /// Only under `exclusive`.
    func writeTicket(_ ticket: Ticket) throws {
        try write(ticket, to: tickets.appendingPathComponent("\(ticket.name).json"))
    }

    /// Only under `exclusive`.
    func removeTicket(_ name: String) {
        let url = tickets.appendingPathComponent("\(name).json")
        let descriptor = held.withLock { $0.removeValue(forKey: url.path) }
        // Only this process's own: another's ticket is its own to withdraw.
        guard let descriptor else { return }
        bestEffort("instances", "removing the ticket \(name)") { try FileManager.default.removeItem(at: url) }
        close(descriptor)
    }

    private func write(_ value: some Encodable, to url: URL) throws {
        let descriptor = try held.withLock { held -> Int32 in
            if let descriptor = held[url.path] { return descriptor }
            let descriptor = try FileLock.open(url)
            // Never waits: the file is new, or its owner is dead, and no one else can lock it under `exclusive`.
            guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
                let code = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                close(descriptor)
                throw code
            }
            held[url.path] = descriptor
            return descriptor
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let data = try encoder.encode(value)
        // In place: a rename would give the name a new, unlocked file.
        let written = data.withUnsafeBytes { pwrite(descriptor, $0.baseAddress, data.count, 0) }
        guard written == data.count, ftruncate(descriptor, off_t(data.count)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    /// Every instance record, split by whether its lock is held. Only under `exclusive`.
    func entries() throws -> (live: [Entry], dead: [Entry]) {
        let found: (live: [Entry], dead: [Entry]) = try records(in: leases)
        return (found.live.sorted { $0.name < $1.name }, found.dead.sorted { $0.name < $1.name })
    }

    /// The tickets of waiters that are alive, first come first. Only under `exclusive`.
    func waiting() throws -> [Ticket] {
        let found: (live: [Ticket], dead: [Ticket]) = try records(in: tickets)
        for ticket in found.dead {
            let url = tickets.appendingPathComponent("\(ticket.name).json")
            bestEffort("instances", "removing the ticket \(ticket.name)") {
                try FileManager.default.removeItem(at: url)
            }
        }
        return found.live.sorted { ($0.since, $0.name) < ($1.since, $1.name) }
    }

    private func records<Record: Decodable>(in directory: URL) throws -> (live: [Record], dead: [Record]) {
        var live: [Record] = []
        var dead: [Record] = []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        where url.pathExtension == "json" {
            let alive = FileLock.isHeld(url)
            guard let data = FileManager.default.contents(atPath: url.path),
                // Unreadable: its owner died writing it, before it could create anything.
                let record = try? decoder.decode(Record.self, from: data)
            else {
                if !alive {
                    bestEffort("instances", "removing \(url.lastPathComponent)") {
                        try FileManager.default.removeItem(at: url)
                    }
                }
                continue
            }
            if alive { live.append(record) } else { dead.append(record) }
        }
        return (live, dead)
    }
}
