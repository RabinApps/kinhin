import Foundation

/// The disk on Linux: a sparse file holding an ext4 file system that `fuse2fs` mounts as this user, so no start needs
/// root. What the host needs once, as root: `fuse2fs`, and `user_allow_other` in `/etc/fuse.conf`.
///
/// A write past its size fails with ENOSPC at the `write` itself, since FUSE passes every write through to `fuse2fs`
/// (no write-back cache). Deleting on it gives nothing back to the host, as with the Mac's image.
extension OutsideRunnerVolume {
    static let mkfs = firstTool(["/usr/sbin/mkfs.ext4", "/sbin/mkfs.ext4"])
    static let fuse2fs = firstTool(["/usr/bin/fuse2fs", "/usr/sbin/fuse2fs", "/sbin/fuse2fs"])
    static let fusermount = firstTool(["/usr/bin/fusermount3", "/bin/fusermount3"])

    /// The image file only holds what was written into it, so it never takes more than its length. What the host adds
    /// is its own map of the file's pieces: ext4 needs one 4 KB block per 340, at worst 1/340 of the file. A full 1 GB
    /// disk's image took 948 MB.
    static func ext4Margin(for limit: Int64) -> Int64 { limit / 256 + (1 << 20) }

    /// - `-m 0`: no blocks kept for root; the whole disk is the step's.
    /// - `^has_journal`: `fuse2fs` cannot write a journal, and the disk lives for one instance only.
    /// - `^resize_inode`: it never grows, so nothing is kept for growing it (37 MB of a 10 GB disk).
    /// - `root_owner`: its top folder is this user's, not root's.
    /// - `lazy_itable_init=1,nodiscard`: the file is new and all holes, which read as zeros, so zeroing the inode tables
    ///   or discarding would only fill the file. No kernel mounts it to initialise them later, and none needs to.
    static func makeFileSystemArguments(image: URL, owner: uid_t, group: gid_t) -> [String] {
        [
            mkfs, "-q", "-F", "-m", "0", "-O", "^has_journal,^resize_inode", "-E",
            "root_owner=\(owner):\(group),lazy_itable_init=1,nodiscard", image.path,
        ]
    }

    /// - `allow_other`: Docker's daemon, which is root, bind-mounts the share folders into a step's container, whose
    ///   processes run as root. FUSE refuses every user but the one who mounted it without this.
    /// - `default_permissions`: the kernel checks modes and owners, and a step's root has only the capabilities it was
    ///   left, as on any disk. Without it `fuse2fs` checks by itself and lets uid 0 do anything.
    /// - Not `fakeroot`: this user, and so the runner, would pass every check as root, files a step left as root's
    ///   included. Not `uid=`/`gid=`: owners must be what they are, for the step's chown back to this user to matter.
    /// - `noexec,nosuid,nodev`: nothing on it runs, also not through `ld.so ./file` or an executable `mmap`, which
    ///   Landlock does not stop; the runner's sandbox keeps the flags on its binds. FUSE mounts of a user are
    ///   `nosuid,nodev` anyway; said here so that it does not depend on that.
    /// - `fuse2fs`'s own defaults stay: `fsname` is the image's path, which `ext4MountPoints` looks for.
    static func mountArguments(image: URL, volume: URL) throws -> [String] {
        // `fuse2fs` passes the path on as `fsname=` in an option list that a comma would end.
        guard !image.path.contains(",") else {
            throw TartError.outsideRunnerUnavailable(
                vm: image.deletingLastPathComponent().lastPathComponent,
                reason: "its folder's path has a comma, which fuse2fs cannot mount")
        }
        return [fuse2fs, image.path, volume.path, "-o", "allow_other,default_permissions,noexec,nosuid,nodev"]
    }

    /// A new, empty disk whose image takes at most `limit` bytes of this host when full, mounted. What an earlier one
    /// held is gone.
    func createExt4(limit: Int64) async throws {
        let bytes = limit - Self.ext4Margin(for: limit)
        let mount = try Self.mountArguments(image: layout.image, volume: layout.volume)
        try await remove()
        // What was written into the folder while nothing was mounted on it.
        try RunDirectory.remove(layout.volume)
        try Paths.createPrivateDirectory(layout.volume)
        // Read-only while nothing is mounted on it, so that nothing lands on the host's disk through it: the runner may
        // write below it, and could not make it writable again.
        guard chmod(layout.volume.path, 0o500) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try makeSparseFile(bytes: bytes)
        try await run(
            Self.makeFileSystemArguments(image: layout.image, owner: geteuid(), group: getegid()),
            "making the runner's disk")
        // `fuse2fs` returns once the disk is mounted and goes on in the background.
        try await run(mount, "mounting the runner's disk")
        guard try Self.available(at: layout.volume, below: layout.root) != nil else {
            throw unavailable("its disk was not mounted")
        }
        guard chmod(layout.volume.path, 0o700) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    private func makeSparseFile(bytes: Int64) throws {
        let fd = systemOpen(layout.image.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { _ = systemClose(fd) }
        guard ftruncate(fd, off_t(bytes)) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    /// Unmounts the image wherever it is mounted, and whatever is mounted at `volume`; also a mount whose `fuse2fs` was
    /// killed, which only the mount table still names. Throws unless both are gone afterwards.
    func unmountExt4() async throws {
        // The last mounted first: it is the one on top. One unmount each, for two mounted on the same folder.
        for point in try Self.mounts(inMountInfo: mountInfo()).filter(isOurs).map(\.point).reversed() {
            try await unmount(point)
        }
        guard try Self.mounts(inMountInfo: mountInfo()).filter(isOurs).isEmpty,
            try Self.available(at: layout.volume, below: layout.root) == nil
        else { throw unavailable("its disk could not be unmounted") }
    }

    private func isOurs(_ mount: Mount) -> Bool {
        mount.point == layout.volume.path || (mount.type.hasPrefix("fuse") && imagePaths.contains(mount.source))
    }

    private var imagePaths: Set<String> {
        Set([layout.image.path, OutsideRunnerLayout.resolved(layout.image)?.path].compactMap { $0 })
    }

    private func unmount(_ point: String) async throws {
        // A file the runner's processes still had open keeps it busy for a moment; lazily, it goes once they close it.
        if try await shell.run([Self.fusermount, "-u", "-q", point], cwd: nil, timeout: 60).succeeded { return }
        _ = try await shell.run([Self.fusermount, "-u", "-z", "-q", point], cwd: nil, timeout: 60)
    }

    /// Where `fuse2fs` mounted the image.
    func ext4MountPoints() throws -> [String] {
        try Self.mounts(inMountInfo: mountInfo()).filter { $0.type.hasPrefix("fuse") && imagePaths.contains($0.source) }
            .map(\.point)
    }

    private func run(_ arguments: [String], _ what: String) async throws {
        let result = try await shell.run(arguments, cwd: nil, timeout: 120)
        guard result.succeeded else { throw unavailable("\(what) failed: \(result.failureExcerpt)") }
    }

    private static func firstTool(_ paths: [String]) -> String {
        paths.first { FileManager.default.isExecutableFile(atPath: $0) } ?? paths[0]
    }

    // MARK: - The mount table

    struct Mount: Equatable, Sendable {
        let point: String
        let type: String
        let source: String
    }

    /// From `/proc/<pid>/mountinfo`: `id parent major:minor root point options [optional…] - type source super-options`.
    /// A line that does not read so is left out.
    static func mounts(inMountInfo text: String) -> [Mount] {
        text.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: " ", omittingEmptySubsequences: false)
            guard fields.count >= 10, let dash = fields.dropFirst(6).firstIndex(of: "-"), dash + 2 < fields.count
            else { return nil }
            return Mount(
                point: unescaped(fields[4]), type: unescaped(fields[dash + 1]), source: unescaped(fields[dash + 2]))
        }
    }

    /// The kernel writes a space, a tab, a newline and a backslash in a field as `\` and three octal digits.
    private static func unescaped(_ field: Substring) -> String {
        var bytes: [UInt8] = []
        var rest = Array(field.utf8)[...]
        while let byte = rest.popFirst() {
            if byte == UInt8(ascii: "\\"), rest.count >= 3,
                let code = UInt8(String(decoding: rest.prefix(3), as: UTF8.self), radix: 8)
            {
                bytes.append(code)
                rest = rest.dropFirst(3)
            } else {
                bytes.append(byte)
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
