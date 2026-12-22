import Foundation

/// Emptying a step's folder where it is, for Linux, where the runner's sandbox has each share mounted on itself.
///
/// Nothing is followed: the folder is opened by a path with no link in it, and everything below it by the folder it is
/// in, with `O_NOFOLLOW`. A link is removed as a link. A folder whose modes would stop the removal is given back to its
/// owner the same way (`fchmodat` with `AT_SYMLINK_NOFOLLOW`, `fchmod` on what was opened). Another file system below it
/// is refused: what is on it is not the step's. A tree deeper than `deepest` is moved up into the folder bit by bit, so
/// that it needs no more than that many open folders, however deep it goes.
extension OutsideRunnerShares {
    static let deepest = 64

    /// Empties the share folder `name` and leaves the folder itself, with its inode, where it was.
    func emptyInPlace(_ name: String) throws {
        let top = Self.openWithoutLinks(
            runnerWork.appendingPathComponent(name, isDirectory: true).path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard top >= 0 else { throw Self.lastError() }
        defer { _ = systemClose(top) }
        let device = try Self.ownFolder(top)
        // Each pass leaves only what was moved up from too deep.
        while try empty(top, top: top, device: device, depth: 1, share: name) {}
    }

    /// Empties the open folder `fd`. True when it moved a folder up into `top`, which is then not empty yet.
    private func empty(_ fd: Int32, top: Int32, device: dev_t, depth: Int, share: String) throws -> Bool {
        var movedUp = false
        for name in try Self.names(in: fd) {
            if Self.unlink(fd, name) { continue }
            let failure = errno
            guard let child = try Self.openFolder(fd, name) else {
                // Not a folder: it went, or turned into a file or a link meanwhile, which goes the same way.
                if Self.unlink(fd, name) { continue }
                throw POSIXError(POSIXErrorCode(rawValue: failure) ?? .EIO)
            }
            defer { _ = systemClose(child) }
            var info = stat()
            guard fstat(child, &info) == 0 else { throw Self.lastError() }
            // Checked before anything below it is changed.
            guard info.st_dev == device else {
                throw TartError.outsideRunnerUnavailable(
                    vm: layout.root.lastPathComponent,
                    reason: "a file system is mounted in the step's '\(share)' folder")
            }
            _ = try Self.ownFolder(child)
            if depth >= Self.deepest {
                let fresh = Array(".kinhin-up-\(UUID().uuidString)".utf8CString)
                guard renameat(fd, name, top, fresh) == 0 else {
                    throw Self.lastError()
                }
                movedUp = true
                continue
            }
            movedUp = try empty(child, top: top, device: device, depth: depth + 1, share: share) || movedUp
            guard unlinkat(fd, name, AT_REMOVEDIR) == 0 || errno == ENOENT else { throw Self.lastError() }
        }
        return movedUp
    }

    /// The names in the open folder `fd`, as the bytes they are: a guest can give a name that is no UTF-8.
    private static func names(in fd: Int32) throws -> [[CChar]] {
        // A listing of its own: "." is never a link, and the caller's descriptor keeps its place.
        let own = openat(fd, ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard own >= 0 else { throw lastError() }
        guard let folder = fdopendir(own) else {
            let error = lastError()
            _ = systemClose(own)
            throw error
        }
        defer { closedir(folder) }
        var names: [[CChar]] = []
        errno = 0
        while let entry = readdir(folder) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { bytes in
                Array(bytes.bindMemory(to: CChar.self).prefix { $0 != 0 }) + [0]
            }
            if name == [46, 0] || name == [46, 46, 0] { continue }
            names.append(name)
        }
        guard errno == 0 else { throw lastError() }
        return names
    }

    /// True when the name is gone, by this call or another.
    private static func unlink(_ fd: Int32, _ name: [CChar]) -> Bool {
        unlinkat(fd, name, 0) == 0 || errno == ENOENT
    }

    /// The folder `name` in `fd`, opened; nil when it is no folder (a link is none) or gone.
    private static func openFolder(_ fd: Int32, _ name: [CChar]) throws -> Int32? {
        let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        for attempt in 0..<2 {
            let child = openat(fd, name, flags)
            if child >= 0 { return child }
            switch errno {
            case ENOTDIR, ELOOP, ENOENT: return nil
            // A folder the step closed: its owner opens it again. The mode goes to the folder, never through a link.
            case EACCES where attempt == 0:
                guard fchmodat(fd, name, 0o700, AT_SYMLINK_NOFOLLOW) == 0 else {
                    if errno == ENOENT { return nil }
                    throw lastError()
                }
            default: throw lastError()
            }
        }
        throw POSIXError(.EACCES)
    }

    /// The device of the open folder `fd`, once it is this user's with every right of its owner, so that what is in it
    /// can be listed and removed.
    private static func ownFolder(_ fd: Int32) throws -> dev_t {
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw lastError() }
        if info.st_mode & S_IRWXU != S_IRWXU {
            guard fchmod(fd, (info.st_mode & 0o7777) | S_IRWXU) == 0 else { throw lastError() }
        }
        return info.st_dev
    }

    private static func lastError() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}
