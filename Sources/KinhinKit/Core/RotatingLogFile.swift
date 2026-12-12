import Foundation

/// Append-only log file that rotates by size: when a write would push it past
/// `maxBytes`, `kinhin.log` becomes `kinhin.log.1`, the previous `.1` becomes
/// `.2`, and so on up to `keep` archives (the oldest is dropped). Not
/// thread-safe on its own; `Log` serializes access with its lock.
final class RotatingLogFile {
    static let defaultMaxBytes: UInt64 = 5 * 1024 * 1024
    static let defaultKeep = 3

    private let url: URL
    private let maxBytes: UInt64
    private let keep: Int
    private var handle: FileHandle?
    private var size: UInt64 = 0

    /// Opens (creating if needed) the log at `url`. Throws when the file
    /// cannot be created or opened so the caller can report it.
    init(url: URL, maxBytes: UInt64 = defaultMaxBytes, keep: Int = defaultKeep) throws {
        self.url = url
        self.maxBytes = maxBytes
        self.keep = max(1, keep)
        try openLive()
    }

    deinit {
        try? handle?.close()  // best-effort at teardown: nothing can act on a failed close
    }

    func append(_ data: Data) throws {
        if size > 0, size + UInt64(data.count) > maxBytes {
            rotate()
        }
        // A rotation that could not reopen the file leaves no handle; try again here so logging resumes as soon as
        // the directory allows it instead of failing until restart.
        if handle == nil { try openLive() }
        guard let handle else { throw CocoaError(.fileWriteUnknown) }
        try handle.write(contentsOf: data)
        size += UInt64(data.count)
    }

    /// Opens the live file for appending. `O_NOFOLLOW` refuses a symlink planted at the path (the open, the mode
    /// change and the writes would otherwise reach whatever it points at), `O_CREAT` makes the create and the open
    /// one step, and `O_APPEND` makes every write land at the end, so two processes (the CLI and the daemon) logging
    /// to one file never overwrite each other.
    private func openLive() throws {
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let opened = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        // A log left world-readable by an older build gets tightened on open (on the descriptor, not the path).
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, fchmod(fd, 0o600) == 0 else {
            let code = POSIXErrorCode(rawValue: errno) ?? .EIO
            try? opened.close()  // the log is unusable anyway; the error below is the one to report
            throw POSIXError(code)
        }
        size = UInt64(info.st_size)
        handle = opened
    }

    /// Shifts the archives and starts a fresh live file. Best effort: whatever step fails (an archive that cannot be
    /// removed or moved, a directory that went read-only) is skipped, and when the live file could not be moved
    /// aside it is emptied in place, so logging goes on either way and the size cap still holds.
    private func rotate() {
        let fm = FileManager.default
        func archive(_ index: Int) -> URL { URL(fileURLWithPath: url.path + ".\(index)") }
        // Drop the oldest, then shift .n-1 -> .n ... .1 -> .2, then live -> .1.
        var moved = true
        do {
            if fm.fileExists(atPath: archive(keep).path) { try fm.removeItem(at: archive(keep)) }
            if keep > 1 {
                for index in stride(from: keep - 1, through: 1, by: -1) where fm.fileExists(atPath: archive(index).path)
                {
                    try fm.moveItem(at: archive(index), to: archive(index + 1))
                }
            }
            try fm.moveItem(at: url, to: archive(1))
        } catch {
            moved = false
        }
        if moved {
            try? handle?.close()  // the descriptor follows the renamed file; reopen the live path
            handle = nil
            do { try openLive() } catch { handle = nil }  // append() retries
        } else if let handle {
            // Could not archive: keep the open descriptor and cut the file down so the cap still holds.
            if ftruncate(handle.fileDescriptor, 0) == 0 { size = 0 }
        }
    }
}
