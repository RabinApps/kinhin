import Foundation

/// Copies a host task's artifacts while processes the task left behind may still be changing its working directory.
///
/// Nothing is resolved by path: each directory is opened below its parent's descriptor without following links, and the
/// bytes come from the descriptor that was checked. A copy is a new owner-only file, so no flags, modes or extended
/// attributes of the task's file come with it.
struct ArtifactCopier {
    let patterns: [String]
    let destination: URL
    private(set) var copied: [String] = []
    private var bytes = 0
    private var full = false

    /// Git's directory, or the file that points at one. A task can put hooks and config there that run on whoever
    /// later runs git on the copies. Compared without case: the Mac's volume usually ignores it.
    static func isGit(_ name: some StringProtocol) -> Bool { name.lowercased() == ".git" }

    /// Directories nested deeper than this are left out: each level holds a descriptor.
    private static let maxDepth = 64

    init(patterns: [String], destination: URL) {
        self.patterns = patterns
        self.destination = destination
    }

    mutating func copy(from workDirectory: URL) throws {
        // The parent may be reached through a link (`/var` on macOS); the work directory itself must not be one.
        let source = workDirectory.deletingLastPathComponent().resolvingSymlinksInPath()
            .appendingPathComponent(workDirectory.lastPathComponent)
        let root = open(source.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard root >= 0 else { return }
        defer { close(root) }
        try walk(root, prefix: "", depth: 0)
    }

    private mutating func walk(_ directory: Int32, prefix: String, depth: Int) throws {
        for name in Self.names(in: directory) where !Self.isGit(name) {
            guard !full else { return }
            var info = stat()
            guard fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            let relative = prefix + name
            switch info.st_mode & S_IFMT {
            case S_IFDIR where depth < Self.maxDepth:
                let child = openat(directory, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                guard child >= 0 else { continue }
                defer { close(child) }
                try walk(child, prefix: relative + "/", depth: depth + 1)
            case S_IFREG where patterns.contains(where: { fnmatch($0, relative, 0) == 0 }):
                try copyFile(name, in: directory, as: relative)
            default:
                continue
            }
        }
    }

    private mutating func copyFile(_ name: String, in directory: Int32, as relative: String) throws {
        // Non-blocking, so a file swapped for a pipe cannot hold the open.
        let source = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard source >= 0 else { return }
        defer { close(source) }
        var info = stat()
        guard fstat(source, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return }
        let room = HostTaskExecutor.maxArtifactBytes - bytes
        guard copied.count < HostTaskExecutor.maxArtifactFiles, info.st_size <= room else { return stop(at: relative) }

        var parts = relative.utf8.split(separator: UInt8(ascii: "/")).map { String(decoding: $0, as: UTF8.self) }
        let file = parts.removeLast()
        let parent = try openDestination(parts)
        defer { close(parent) }
        let target = openat(parent, file, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
        guard target >= 0 else { throw Self.lastError() }
        defer { close(target) }
        // Exactly 0600 whatever the process umask is.
        guard fchmod(target, 0o600) == 0 else { throw Self.lastError() }
        // The size above is only what the file held then: the limit applies to what is read.
        guard let count = try Self.transfer(from: source, to: target, limit: room) else {
            unlinkat(parent, file, 0)
            return stop(at: relative)
        }
        bytes += count
        copied.append(relative)
    }

    private mutating func stop(at relative: String) {
        full = true
        Log.warn("tasks", "artifact limit reached; \(relative) and later files were not collected")
    }

    /// The directory for a copy, made below `destination` one level at a time and never through a link.
    private func openDestination(_ parts: [String]) throws -> Int32 {
        try Paths.createPrivateDirectory(destination)
        var current = open(destination.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard current >= 0 else { throw Self.lastError() }
        for part in parts {
            if mkdirat(current, part, 0o700) != 0, errno != EEXIST {
                let error = Self.lastError()
                close(current)
                throw error
            }
            let next = openat(current, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            let error = Self.lastError()
            close(current)
            guard next >= 0 else { throw error }
            current = next
        }
        return current
    }

    /// The bytes copied, or nil when the source holds more than `limit`.
    private static func transfer(from source: Int32, to target: Int32, limit: Int) throws -> Int? {
        var buffer = [UInt8](repeating: 0, count: 64 * 1_024)
        var total = 0
        while true {
            let count = buffer.withUnsafeMutableBytes { read(source, $0.baseAddress, $0.count) }
            if count == 0 { return total }
            if count < 0 {
                if errno == EINTR { continue }
                throw lastError()
            }
            total += count
            guard total <= limit else { return nil }
            var offset = 0
            while offset < count {
                let written = buffer.withUnsafeBytes {
                    write(target, $0.baseAddress.map { $0 + offset }, count - offset)
                }
                if written < 0 {
                    if errno == EINTR { continue }
                    throw lastError()
                }
                offset += written
            }
        }
    }

    /// The entries of `directory`, sorted. A directory that cannot be read has none.
    private static func names(in directory: Int32) -> [String] {
        // A descriptor of its own: `closedir` closes the one it was given.
        let copy = openat(directory, ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard copy >= 0 else { return [] }
        guard let stream = fdopendir(copy) else {
            close(copy)
            return []
        }
        defer { closedir(stream) }
        var names: [String] = []
        while let entry = readdir(stream) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { raw in
                String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
            }
            if name != "." && name != ".." { names.append(name) }
        }
        return names.sorted()
    }

    private static func lastError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
