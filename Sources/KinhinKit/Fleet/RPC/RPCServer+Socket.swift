import Foundation

// MARK: - Socket directory and path

extension RPCServer {
    /// Makes sure `directory` is a real directory owned by this user and restricts it to them. A symlink is
    /// refused rather than followed, so `chmod` can never land on whatever it points at.
    static func prepareDirectory(_ directory: URL) throws {
        var info = stat()
        if lstat(directory.path, &info) != 0 {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            guard lstat(directory.path, &info) == 0 else { throw RPCError.permissionsFailed(directory.path) }
        }
        guard (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == geteuid() else {
            throw RPCError.unsafeSocketPath(directory.path)
        }
        // The socket takes unauthenticated commands (stop, token swaps, VM deletes): only the owning user may
        // reach it. fchmod on a descriptor opened without following links closes the lstat-to-chmod race.
        let fd = systemOpen(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw RPCError.unsafeSocketPath(directory.path) }
        defer { _ = systemClose(fd) }
        var opened = stat()
        guard fstat(fd, &opened) == 0, opened.st_uid == geteuid(), (opened.st_mode & S_IFMT) == S_IFDIR,
            fchmod(fd, 0o700) == 0
        else { throw RPCError.permissionsFailed(directory.path) }
    }

    /// Removes a leftover socket file so `bind` can reuse the path. Only a socket owned by this user that
    /// nobody answers on goes; a live daemon's socket, a symlink, a directory or any other file is refused and left alone.
    static func removeStaleSocket(at url: URL) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return }
        guard (info.st_mode & S_IFMT) == S_IFSOCK, info.st_uid == geteuid() else {
            throw RPCError.unsafeSocketPath(url.path)
        }
        switch probe(url.path) {
        case .answering: throw RPCError.alreadyServing(url.path)
        case .refused:
            guard unlink(url.path) == 0 || errno == ENOENT else { throw RPCError.bindFailed(url.path) }
        case .unknown: throw RPCError.bindFailed(url.path)
        }
    }

    private enum Probe { case answering, refused, unknown }

    /// Whether a process accepts connections on the socket file at `path`.
    private static func probe(_ path: String) -> Probe {
        let fd = socket(AF_UNIX, streamSocketType, 0)
        guard fd >= 0 else { return .unknown }
        defer { _ = systemClose(fd) }
        // Non-blocking: a full backlog (a busy daemon) must not hang the probe, and it counts as alive.
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < 104 else { return .unknown }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                connect(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if result == 0 { return .answering }
        switch errno {
        case ECONNREFUSED, ENOENT: return .refused
        case EAGAIN, EINPROGRESS: return .answering
        default: return .unknown
        }
    }
}
