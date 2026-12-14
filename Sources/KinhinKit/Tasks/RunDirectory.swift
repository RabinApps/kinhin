import Foundation

/// Removing what a run left behind. A task decides the flags and modes of the files it hands over, and an immutable
/// file or a closed directory among them must not keep them on disk or in the way of the next attempt.
enum RunDirectory {
    /// Removes `url` and all below it; nothing when there is nothing there. Links are removed, never followed.
    static func remove(_ url: URL) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return }
        unlock(url.path)
        try FileManager.default.removeItem(at: url)
    }

    /// Clears the immutable and append-only flags below `path` and gives the owner back each directory. Best effort:
    /// the removal that follows reports what is still in the way.
    private static func unlock(_ path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        #if canImport(Darwin)
            if info.st_flags & UInt32(UF_IMMUTABLE | UF_APPEND) != 0 {
                _ = lchflags(path, info.st_flags & ~UInt32(UF_IMMUTABLE | UF_APPEND))
            }
        #endif
        guard info.st_mode & S_IFMT == S_IFDIR else { return }
        if info.st_mode & S_IRWXU != S_IRWXU { _ = chmod(path, (info.st_mode & 0o7777) | S_IRWXU) }
        // An unreadable directory is left for the removal to report.
        for name in (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [] {
            unlock(path + "/" + name)
        }
    }
}
