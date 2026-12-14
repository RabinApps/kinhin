import Foundation

/// Reads kinhin's own JSON state files (fleet records, project images, scale-set
/// sessions). A missing file is simply "no state". A file that exists but can't
/// be read or decoded is moved aside to `<name>.corrupt-<UTC timestamp>` in the
/// same directory before the caller starts empty, so the next save cannot
/// overwrite the evidence, and the loss is logged as an error naming the copy.
enum StateFile {
    enum Load<Value> {
        /// No file: nothing was ever saved (or it was cleared).
        case missing
        case loaded(Value)
        /// The file was unreadable. `keptAt` is where its bytes are now: the
        /// quarantined copy, or the original path when the move failed.
        case corrupt(keptAt: URL)
    }

    /// The most a state file may hold. The largest honest one (fleet records, the task list, the healing journal) is
    /// well under a megabyte; the cap only has to stop a planted or runaway file from exhausting memory at startup.
    static let maxBytes = 64 * 1024 * 1024

    struct Unreadable: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
    }

    /// The bytes of `file`, at most `maxBytes`. Throws for a file that is not a regular file (a FIFO would block the
    /// read for ever, a device never ends) or holds more than the cap. Never reads past the cap, whatever the size
    /// the file claims.
    static func readBounded(_ file: URL, maxBytes: Int = StateFile.maxBytes) throws -> Data {
        // O_NONBLOCK: opening a planted FIFO must not wait for a writer.
        let fd = open(file.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }  // read-only descriptor: nothing can act on a failed close
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        guard (info.st_mode & S_IFMT) == S_IFREG else { throw Unreadable(reason: "not a regular file") }
        guard info.st_size <= maxBytes else {
            throw Unreadable(reason: "\(info.st_size) bytes is over the \(maxBytes)-byte limit")
        }
        let data = try handle.read(upToCount: maxBytes + 1) ?? Data()
        guard data.count <= maxBytes else { throw Unreadable(reason: "grew past the \(maxBytes)-byte limit") }
        return data
    }

    static func load<Value>(
        _ file: URL, component: String, now: Date = Date(), maxBytes: Int = StateFile.maxBytes,
        decode: (Data) throws -> Value
    ) -> Load<Value> {
        // `lstat`-style: a dangling symlink still exists as an entry and is quarantined, not mistaken for no state.
        var entry = stat()
        guard lstat(file.path, &entry) == 0 else { return .missing }
        let failure: Error
        do {
            return .loaded(try decode(readBounded(file, maxBytes: maxBytes)))
        } catch {
            failure = error
        }
        let kept = quarantine(file, component: component, now: now) ?? file
        Log.error(
            component,
            "could not read \(file.path) (\(failure.localizedDescription)); starting empty, unreadable copy kept at \(kept.path)"
        )
        return .corrupt(keptAt: kept)
    }

    /// Moves `file` to a free `<name>.corrupt-<timestamp>` sibling; nil (and a
    /// logged warning) when the move fails.
    static func quarantine(_ file: URL, component: String, now: Date = Date()) -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let base = "\(file.lastPathComponent).corrupt-\(formatter.string(from: now))"
        let directory = file.deletingLastPathComponent()
        var target = directory.appendingPathComponent(base)
        var suffix = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = directory.appendingPathComponent("\(base)-\(suffix)")
            suffix += 1
        }
        var moved: URL?
        bestEffort(component, "moving unreadable \(file.path) aside") {
            try FileManager.default.moveItem(at: file, to: target)
            moved = target
        }
        return moved
    }
}
