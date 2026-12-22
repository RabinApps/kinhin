import Foundation

/// Removing what a run left behind. A task decides the flags, modes and ACLs of the files it leaves, and an immutable
/// file, a closed directory or one that denies deleting must not keep them on disk or in the way of the next attempt.
enum RunDirectory {
    /// Removes `url` and all below it; nothing when there is nothing there. Links are removed, never followed. Refuses,
    /// and removes nothing, when `url` or a folder below it has a volume mounted on it: removing would delete what is on
    /// that volume, and its mount point would stay all the same.
    static func remove(_ url: URL) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return }
        var parent = stat()
        var mounts: [String] = []
        // The folder it is in, followed: `/tmp` is a link on another volume than the folder it leads to.
        if stat(url.deletingLastPathComponent().path, &parent) == 0, parent.st_dev != info.st_dev {
            mounts = [url.path]
        } else {
            unlock(url.path, on: info.st_dev, mounts: &mounts)
        }
        guard mounts.isEmpty else {
            throw CocoaError(
                .fileWriteNoPermission,
                userInfo: [
                    NSFilePathErrorKey: url.path,
                    NSLocalizedDescriptionKey: "\(url.path) cannot be removed: a volume is mounted at \(mounts[0])",
                ])
        }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            // Folders can be nested deeper than a path can name, which Foundation does not remove.
            guard info.st_mode & S_IFMT == S_IFDIR, flatten(url.path) else { throw error }
            try FileManager.default.removeItem(at: url)
        }
    }

    /// Empties the folders in `top`, moving the folders in them up beside them, until there are none: no path gets longer
    /// than two names below `top`, however deep the tree was. False when something is in the way.
    private static func flatten(_ top: String) -> Bool {
        let manager = FileManager.default
        while true {
            guard let names = try? manager.contentsOfDirectory(atPath: top) else { return false }  // the caller reports
            let folders = names.map { top + "/" + $0 }.filter(isFolder)
            if folders.isEmpty { return true }
            for folder in folders {
                unlockItem(folder)
                guard let inner = try? manager.contentsOfDirectory(atPath: folder) else { return false }  // as above
                for name in inner {
                    let item = folder + "/" + name
                    unlockItem(item)
                    let gone = isFolder(item) ? rename(item, top + "/" + UUID().uuidString) : unlink(item)
                    guard gone == 0 else { return false }
                }
                guard rmdir(folder) == 0 else { return false }
            }
        }
    }

    private static func isFolder(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    /// Clears the immutable and append-only flags and the ACLs below `path` and gives the owner back each directory. Best
    /// effort: the removal that follows reports what is still in the way. A folder on another volume than `device` is
    /// added to `mounts` and left as it is.
    private static func unlock(_ path: String, on device: dev_t, mounts: inout [String]) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        guard info.st_dev == device else {
            mounts.append(path)
            return
        }
        unlockItem(path)
        guard info.st_mode & S_IFMT == S_IFDIR else { return }
        // An unreadable directory is left for the removal to report.
        for name in (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [] {
            unlock(path + "/" + name, on: device, mounts: &mounts)
        }
    }

    private static func unlockItem(_ path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        #if canImport(Darwin)
            if info.st_flags & UInt32(UF_IMMUTABLE | UF_APPEND) != 0 {
                _ = lchflags(path, info.st_flags & ~UInt32(UF_IMMUTABLE | UF_APPEND))
            }
            // An empty list in place of the one there; on the link itself, never its target.
            if let empty = acl_init(1) {
                _ = acl_set_link_np(path, ACL_TYPE_EXTENDED, empty)
                acl_free(UnsafeMutableRawPointer(empty))
            }
        #endif
        guard info.st_mode & S_IFMT == S_IFDIR else { return }
        if info.st_mode & S_IRWXU != S_IRWXU { _ = chmod(path, (info.st_mode & 0o7777) | S_IRWXU) }
    }
}
