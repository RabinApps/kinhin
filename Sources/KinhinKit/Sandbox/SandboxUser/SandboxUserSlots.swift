import Foundation

/// Holds one sandbox user for one run. The lock is a file of the pool itself, not of a support directory, so the
/// daemon, `kinhin task run` and a second config all see it; the pool users cannot open it.
///
/// The file says whether the user may still hold a run's processes or files: it is marked before the run and cleared
/// once they are gone, so a sweep finds what a crash left behind.
struct SandboxUserSlot: Sendable {
    let account: SandboxUserAccount
    private let lock: FileLock

    private init(account: SandboxUserAccount, lock: FileLock) {
        self.account = account
        self.lock = lock
    }

    static let dirtyMarker = "in use\n"

    /// The first free account, nil when all are held.
    static func take(from accounts: [SandboxUserAccount]) throws -> SandboxUserSlot? {
        for account in accounts {
            guard FileManager.default.fileExists(atPath: account.lockFile) else {
                throw SandboxError.separateUser("\(account.lockFile) is missing; install the sandbox users again")
            }
            do {
                return SandboxUserSlot(
                    account: account, lock: try FileLock(url: URL(fileURLWithPath: account.lockFile), wait: false))
            } catch let error as POSIXError where error.code == .EWOULDBLOCK {
                continue
            }
        }
        return nil
    }

    static func isDirty(_ account: SandboxUserAccount) -> Bool {
        // An unreadable file is reported by `take`; nothing is cleaned on a guess.
        let size = (try? FileManager.default.attributesOfItem(atPath: account.lockFile))?[.size] as? Int
        return (size ?? 0) > 0
    }

    /// Written in place: replacing the file would give a second holder a lock of its own.
    func mark(dirty: Bool) throws {
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: account.lockFile))
        defer { bestEffort("sandbox", "closing \(account.name)'s lock file") { try handle.close() } }
        try handle.truncate(atOffset: 0)
        if dirty { try handle.write(contentsOf: Data(Self.dirtyMarker.utf8)) }
    }
}
