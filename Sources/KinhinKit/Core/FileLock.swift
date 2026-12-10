import Foundation

/// An exclusive `flock` on a file, held until the object goes away or the process ends.
final class FileLock: Sendable {
    private let descriptor: Int32

    /// Opens (creating, owner-only) and locks `url`. With `wait` false, throws `POSIXError(.EWOULDBLOCK)` when another
    /// holder has it.
    init(url: URL, wait: Bool) throws {
        let descriptor = try Self.open(url)
        while flock(descriptor, wait ? LOCK_EX : LOCK_EX | LOCK_NB) != 0 {
            guard errno == EINTR else {
                let code = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                close(descriptor)
                throw code
            }
        }
        self.descriptor = descriptor
    }

    deinit {
        // Closing releases the lock.
        close(descriptor)
    }

    /// `O_CLOEXEC`: a child that outlives this process must not keep the lock.
    static func open(_ url: URL) throws -> Int32 {
        let descriptor = Darwin.open(url.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return descriptor
    }

    /// Whether anyone holds a lock on the existing file at `url`. A file that cannot be opened reads as held, so
    /// nothing is deleted on a guess.
    static func isHeld(_ url: URL) -> Bool {
        let descriptor = Darwin.open(url.path, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return true }
        defer { close(descriptor) }
        return flock(descriptor, LOCK_SH | LOCK_NB) != 0
    }
}
