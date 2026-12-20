import Foundation

/// Adds up what a folder takes of this Mac's disk, while a job that may be hostile changes it.
///
/// It counts allocated blocks, so a sparse file counts for what it really holds, and a file with several hard links once.
/// It follows no link and stays on the folder's volume. Time and memory are bounded by `entries` and `folders`: a job can
/// make files faster than anyone can count them.
struct OutsideRunnerDiskUse: Sendable {
    enum Finding: Equatable, Sendable {
        /// Everything was counted, and it is within the limits.
        case within(bytes: Int64)
        /// Counting stopped here; there may be more.
        case tooLarge(bytes: Int64)
        case tooManyFiles
        case unreadable(String)
    }

    var bytes: Int64
    var entries = 1_000_000
    /// Folders found and not yet read; each one's path is kept in memory.
    var folders = 100_000

    /// Ends early, with what it has, when the task is cancelled.
    func measure(_ root: URL) -> Finding {
        let top = systemOpen(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard top >= 0 else { return .unreadable(Self.reason(errno)) }
        defer { _ = systemClose(top) }
        var info = stat()
        guard fstat(top, &info) == 0 else { return .unreadable(Self.reason(errno)) }
        var count = Count(volume: info.st_dev)
        while let path = count.waiting.popLast(), !Task.isCancelled {
            if let finding = add(path, below: top, to: &count) { return finding }
        }
        return .within(bytes: count.bytes)
    }

    private struct Count {
        let volume: dev_t
        var bytes: Int64 = 0
        var entries = 0
        /// Inodes with more than one name.
        var linked: Set<UInt64> = []
        /// C strings without their end, relative to the top: the names are the job's, and are not decoded.
        var waiting: [[CChar]] = [[]]
    }

    /// Reads one folder. A path rather than open parents: a deep tree must not use up this process's files.
    private func add(_ path: [CChar], below top: Int32, to count: inout Count) -> Finding? {
        let folder = openat(
            top, path.isEmpty ? [CChar(UInt8(ascii: ".")), 0] : path + [0],
            O_RDONLY | O_DIRECTORY | O_CLOEXEC | OutsideRunnerShares.followNoLink)
        guard folder >= 0 else { return Self.failure(errno) }
        guard let stream = fdopendir(folder) else {
            let code = errno
            _ = systemClose(folder)
            return .unreadable(Self.reason(code))
        }
        defer { closedir(stream) }
        while true {
            errno = 0
            guard let entry = readdir(stream) else { return errno == 0 ? nil : Self.failure(errno) }
            let finding = withUnsafePointer(to: &entry.pointee.d_name) { raw in
                raw.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: raw.pointee)) {
                    add(entry: $0, in: folder, at: path, to: &count)
                }
            }
            if let finding { return finding }
        }
    }

    private func add(
        entry name: UnsafePointer<CChar>, in folder: Int32, at path: [CChar], to count: inout Count
    ) -> Finding? {
        guard strcmp(name, ".") != 0, strcmp(name, "..") != 0 else { return nil }
        count.entries += 1
        guard count.entries <= entries else { return .tooManyFiles }
        var info = stat()
        guard fstatat(folder, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { return Self.failure(errno) }
        guard info.st_dev == count.volume else { return nil }
        let isFolder = info.st_mode & S_IFMT == S_IFDIR
        if !isFolder, info.st_nlink > 1, !count.linked.insert(UInt64(info.st_ino)).inserted { return nil }
        count.bytes += Int64(info.st_blocks) * 512
        guard count.bytes <= bytes else { return .tooLarge(bytes: count.bytes) }
        guard isFolder else { return nil }
        guard count.waiting.count < folders else { return .tooManyFiles }
        let separator = path.isEmpty ? [] : [CChar(UInt8(ascii: "/"))]
        count.waiting.append(path + separator + UnsafeBufferPointer(start: name, count: strlen(name)))
        return nil
    }

    /// What was moved or deleted meanwhile is no failure. Anything else could hide files, a folder its owner may not read
    /// and a path too long to open among them.
    private static func failure(_ code: Int32) -> Finding? {
        [ENOENT, ENOTDIR, ELOOP].contains(code) ? nil : .unreadable(reason(code))
    }

    private static func reason(_ code: Int32) -> String { String(cString: strerror(code)) }
}
