import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Copies programs, as root, out of folders the installing user controls.
///
/// No path is trusted twice: each folder is opened below its parent's descriptor without following links, what is
/// checked is the open descriptor, and bytes come from and go to descriptors only. A link, pipe or folder swapped in
/// while this runs makes it fail, not read or write somewhere else.
struct SandboxToolFiles {
    /// Who owns what is written: root, except in tests.
    var owner: uid_t = 0
    var group: gid_t = 0
    /// Nothing is copied that this user could not read: the copy is readable by everyone.
    var installer: uid_t

    /// Most entries, bytes and nested folders of a copied package.
    var maxEntries = 50_000
    var maxBytes = 1 << 30
    static let maxDepth = 64

    /// Groups that administer a Mac (`wheel`, `admin`), which may write in `/usr/local`.
    private static let adminGroups: Set<gid_t> = [0, 80]

    /// A descriptor, closed when it is no longer used.
    final class Handle {
        let descriptor: Int32
        init(_ descriptor: Int32) { self.descriptor = descriptor }
        deinit { _ = systemClose(descriptor) }
    }

    // MARK: - Opening

    /// The regular file at `path` (a link to one is resolved), opened for reading.
    func source(_ path: String) throws -> (file: Handle, path: String) {
        let real = try Self.resolved(path)
        let parent = try sourceFolder((real as NSString).deletingLastPathComponent)
        return (try sourceFile((real as NSString).lastPathComponent, in: parent, path: real), real)
    }

    /// The folder at `path`, which must hold no link, opened for reading.
    func sourceFolder(_ path: String) throws -> Handle {
        try walk(path) { info, walked in
            guard info.st_mode & S_IXOTH != 0 || (info.st_uid == installer && info.st_mode & S_IXUSR != 0) else {
                throw Self.refused("\(walked) is closed to the user who installs")
            }
        }
    }

    private func sourceFile(_ name: String, in folder: Handle, path: String) throws -> Handle {
        // Non-blocking, so a pipe put in place of the file cannot hold the open.
        let file = try Self.opened(
            openat(folder.descriptor, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC), "opening \(path)")
        let info = try Self.info(file, path)
        guard info.st_mode & S_IFMT == S_IFREG else { throw Self.refused("\(path) is not a regular file") }
        try checkSource(info, path)
        return file
    }

    func checkSource(_ info: stat, _ path: String) throws {
        guard info.st_mode & S_IROTH != 0 || info.st_uid == installer else {
            throw Self.refused("\(path) is closed to the user who installs")
        }
        guard info.st_mode & S_IWOTH == 0 else { throw Self.refused("\(path) can be changed by every user") }
    }

    /// The folder at `path`, made where it is missing, to write in. Each folder on the way must be a real one that only
    /// root, the installing user or an administrator can change. The last two are what Homebrew makes of `/usr/local`
    /// on an Intel Mac; they can replace what is put there, as they can replace Homebrew's own programs.
    func destination(_ path: String) throws -> Handle {
        try walk(path, create: .ifMissing) { info, walked in
            guard [0, owner, installer].contains(info.st_uid) else {
                throw Self.refused("\(walked) belongs to another user")
            }
            let sticky = info.st_mode & S_ISVTX != 0
            guard info.st_mode & S_IWOTH == 0 || sticky else {
                throw Self.refused("\(walked) can be changed by every user")
            }
            guard info.st_mode & S_IWGRP == 0 || sticky || Self.adminGroups.contains(info.st_gid) else {
                throw Self.refused("\(walked) can be changed by a group that does not administer this Mac")
            }
        }
    }

    /// What to do about a folder that is not there.
    private enum Creation { case no, ifMissing, always }

    private func walk(_ path: String, create: Creation = .no, check: (stat, String) throws -> Void) throws -> Handle {
        guard path.hasPrefix("/") else { throw Self.refused("\(path) is not an absolute path") }
        var current = try Self.opened(systemOpen("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC), "opening /")
        var walked = ""
        for part in path.split(separator: "/").map(String.init) {
            walked += "/\(part)"
            current = try folder(part, in: current, path: walked, create: create)
            try check(try Self.info(current, walked), walked)
        }
        return current
    }

    private func folder(_ name: String, in parent: Handle, path: String, create: Creation) throws -> Handle {
        let made = create != .no && mkdirat(parent.descriptor, name, 0o700) == 0
        guard made || create != .always else { throw Self.failure("creating \(path)") }
        let descriptor = openat(parent.descriptor, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else {
            guard errno == ELOOP || errno == ENOTDIR else { throw Self.failure("opening \(path)") }
            throw Self.refused("\(path) is a link or not a folder")
        }
        let handle = Handle(descriptor)
        // Whatever the umask is.
        if made { try seal(handle, mode: 0o755, path) }
        return handle
    }

    // MARK: - Writing

    /// Copies `source` to `name` in `folder`, replacing what is there (a link itself, never its target).
    func place(_ source: Handle, as name: String, in folder: Handle) throws {
        try staged(name, in: folder) { staging in
            var room = maxBytes
            try copy(source, to: staging, in: folder, mode: 0o755, room: &room)
        }
    }

    func placeLink(to target: String, as name: String, in folder: Handle) throws {
        try staged(name, in: folder) { staging in
            guard symlinkat(target, folder.descriptor, staging) == 0 else { throw Self.failure("linking \(name)") }
        }
    }

    /// Copies the package `source` to the folder `name` in `folder`, replacing the one there as a whole.
    func placeTree(_ source: Handle, as name: String, in folder: Handle, checking: (Handle) throws -> Void) throws {
        try checkSource(try Self.info(source, name), name)
        let old = ".\(name).\(getpid()).old"
        try remove(old, in: folder)
        try staged(name, in: folder) { staging in
            let copy = try self.folder(staging, in: folder, path: staging, create: .always)
            var budget = Budget(entries: maxEntries, bytes: maxBytes)
            try copyTree(source, to: copy, path: "", depth: 0, budget: &budget)
            try checking(copy)
            if renameat(folder.descriptor, name, folder.descriptor, old) != 0, errno != ENOENT {
                throw Self.failure("moving the old \(name) away")
            }
        } undo: {
            _ = renameat(folder.descriptor, old, folder.descriptor, name)
        }
        try remove(old, in: folder)
    }

    /// Has `make` create a file, link or folder under a name of its own, then renames it to `name`.
    private func staged(
        _ name: String, in folder: Handle, make: (String) throws -> Void, undo: () -> Void = {}
    ) throws {
        let staging = ".\(name).\(getpid()).tmp"
        try remove(staging, in: folder)
        do {
            try make(staging)
            guard renameat(folder.descriptor, staging, folder.descriptor, name) == 0 else {
                let error = Self.failure("replacing \(name)")
                undo()
                throw error
            }
        } catch {
            // The first error is the one to report; a staged leftover is removed by the next install.
            try? remove(staging, in: folder)
            throw error
        }
    }

    private func copy(_ source: Handle, to name: String, in folder: Handle, mode: mode_t, room: inout Int) throws {
        let target = try Self.opened(
            openat(folder.descriptor, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600)),
            "creating \(name)")
        guard let count = try ArtifactCopier.transfer(from: source.descriptor, to: target.descriptor, limit: room)
        else { throw Self.refused("the programs to copy are larger than expected") }
        room -= count
        try seal(target, mode: mode, name)
        guard fsync(target.descriptor) == 0 else { throw Self.failure("writing \(name)") }
    }

    private func seal(_ handle: Handle, mode: mode_t, _ path: String) throws {
        guard fchown(handle.descriptor, owner, group) == 0, fchmod(handle.descriptor, mode) == 0 else {
            throw Self.failure("setting the owner of \(path)")
        }
    }

    // MARK: - Trees

    private struct Budget {
        var entries: Int
        var bytes: Int
    }

    private func copyTree(_ source: Handle, to target: Handle, path: String, depth: Int, budget: inout Budget) throws {
        guard depth < Self.maxDepth else { throw Self.refused("\(path) is nested too deep") }
        for name in ArtifactCopier.names(in: source.descriptor) {
            let relative = path + name
            budget.entries -= 1
            guard budget.entries >= 0 else { throw Self.refused("the package holds too many files") }
            var info = stat()
            guard fstatat(source.descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
                throw Self.failure("looking at \(relative)")
            }
            switch info.st_mode & S_IFMT {
            case S_IFDIR:
                let from = try folder(name, in: source, path: relative, create: .no)
                try checkSource(try Self.info(from, relative), relative)
                let to = try folder(name, in: target, path: relative, create: .always)
                try copyTree(from, to: to, path: relative + "/", depth: depth + 1, budget: &budget)
            case S_IFREG:
                let file = try sourceFile(name, in: source, path: relative)
                let runs = try Self.info(file, relative).st_mode & S_IXUSR != 0
                try copy(file, to: name, in: target, mode: runs ? 0o755 : 0o644, room: &budget.bytes)
            case S_IFLNK:
                let link = try Self.linkTarget(name, in: source, path: relative)
                guard Self.staysInside(link, depth: depth) else {
                    throw Self.refused("\(relative) is a link out of the package, to \(link)")
                }
                guard symlinkat(link, target.descriptor, name) == 0 else { throw Self.failure("linking \(relative)") }
            default:
                throw Self.refused("\(relative) is not a file, a folder or a link")
            }
        }
    }

    /// Whether a link `depth` folders below the top of a tree leads into it. Only leading `..` are counted: one after a
    /// name would go up from wherever that name leads.
    static func staysInside(_ target: String, depth: Int) -> Bool {
        guard !target.isEmpty, !target.hasPrefix("/") else { return false }
        let parts = target.split(separator: "/").filter { $0 != "." }
        let up = parts.prefix { $0 == ".." }.count
        return up <= depth && !parts.dropFirst(up).contains("..")
    }

    private static func linkTarget(_ name: String, in folder: Handle, path: String) throws -> String {
        var buffer = [UInt8](repeating: 0, count: Int(PATH_MAX))
        let count = buffer.withUnsafeMutableBytes { raw in
            // Never nil: the buffer is not empty.
            raw.bindMemory(to: CChar.self).baseAddress.map { readlinkat(folder.descriptor, name, $0, raw.count) } ?? -1
        }
        guard count >= 0 else { throw failure("reading the link \(path)") }
        return String(decoding: buffer.prefix(count), as: UTF8.self)
    }

    /// Removes `name` from `folder`, with all below it when it is a folder. Links are removed, never followed.
    func remove(_ name: String, in folder: Handle, depth: Int = 0) throws {
        var info = stat()
        guard fstatat(folder.descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            guard errno == ENOENT else { throw Self.failure("looking at \(name)") }
            return
        }
        let isFolder = info.st_mode & S_IFMT == S_IFDIR
        if isFolder {
            guard depth <= Self.maxDepth else { throw Self.refused("\(name) is nested too deep") }
            let inner = try self.folder(name, in: folder, path: name, create: .no)
            for entry in ArtifactCopier.names(in: inner.descriptor) { try remove(entry, in: inner, depth: depth + 1) }
        }
        guard unlinkat(folder.descriptor, name, isFolder ? AT_REMOVEDIR : 0) == 0 else {
            throw Self.failure("removing \(name)")
        }
    }

    // MARK: - Reading what was opened

    /// Up to `limit` bytes of `name` in `folder`, which must be a regular file.
    func read(_ name: String, in folder: Handle, limit: Int = 1 << 20) throws -> Data {
        Self.bytes(of: try sourceFile(name, in: folder, path: name), at: 0, count: limit)
    }

    /// The bytes at `offset`, fewer at the end of the file.
    static func bytes(of file: Handle, at offset: Int, count: Int) -> Data {
        var buffer = [UInt8](repeating: 0, count: count)
        let read = buffer.withUnsafeMutableBytes { pread(file.descriptor, $0.baseAddress, $0.count, off_t(offset)) }
        return Data(buffer.prefix(max(0, read)))
    }

    static func resolved(_ path: String) throws -> String {
        guard let buffer = realpath(path, nil) else { throw failure("resolving \(path)") }
        defer { free(buffer) }
        return String(cString: buffer)
    }

    private static func info(_ handle: Handle, _ path: String) throws -> stat {
        var info = stat()
        guard fstat(handle.descriptor, &info) == 0 else { throw failure("looking at \(path)") }
        return info
    }

    private static func opened(_ descriptor: Int32, _ what: String) throws -> Handle {
        guard descriptor >= 0 else { throw failure(what) }
        return Handle(descriptor)
    }

    static func refused(_ why: String) -> SandboxError { .separateUser("\(why), so it is not used") }

    private static func failure(_ what: String) -> SandboxError {
        .separateUser("\(what): \(String(cString: strerror(errno)))")
    }
}
