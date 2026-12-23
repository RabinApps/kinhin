import CKinhinSandbox
import Foundation

/// The folders of the runner's work directory that a guest may have: `work/<runner>/{tmp,build,artifact,cache,ssh}`.
struct OutsideRunnerShares: Sendable {
    let layout: OutsideRunnerLayout
    /// The runner's UUID without braces, as Atlassian names its folder.
    let runnerFolder: String

    var runnerWork: URL { layout.work.appendingPathComponent(runnerFolder, isDirectory: true) }

    /// The real folder behind `share`. Its path must be the one place it belongs, spelled as the runner spells it, and
    /// neither it nor a folder above it, up to the work directory, a symbolic link.
    func folder(for share: OutsideRunnerRequest.Share) throws -> (url: URL, inode: UInt64) {
        let refused = OutsideRunnerRequest.Refused(what: "sharing '\(share.path.prefix(200))'")
        guard OutsideRunnerRequest.shareNames.contains(share.name),
            share.path == "\(layout.linkedWork.path)/\(runnerFolder)/\(share.name)"
        else { throw refused }
        let folder = runnerWork.appendingPathComponent(share.name, isDirectory: true)
        guard Self.inode(ofFolder: layout.work) != nil, Self.inode(ofFolder: runnerWork) != nil,
            let inode = Self.inode(ofFolder: folder), Self.hasNoLink(folder, inode: inode)
        else { throw refused }
        return (folder, inode)
    }

    /// Whether the path to `folder` has no link in it and ends at `inode`.
    private static func hasNoLink(_ folder: URL, inode: UInt64) -> Bool {
        #if canImport(Darwin)
            OutsideRunnerLayout.resolved(folder)?.path == folder.path
        #else
            let fd = openWithoutLinks(folder.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            guard fd >= 0 else { return false }
            defer { _ = systemClose(fd) }
            var info = stat()
            return fstat(fd, &info) == 0 && UInt64(info.st_ino) == inode
        #endif
    }

    func inode(of name: String) -> UInt64? { Self.inode(ofFolder: runnerWork.appendingPathComponent(name)) }

    /// nil unless `url` itself is a folder of this user.
    private static func inode(ofFolder url: URL) -> UInt64? {
        var info = stat()
        guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == geteuid() else {
            return nil
        }
        return UInt64(info.st_ino)
    }

    /// The folders a guest gets, by name. The guest gets a copy of `tmp`, not the folder: the runner's scripts for this
    /// Mac are in there, `bash` reads them as it goes, and a guest that rewrote one would run its own commands here.
    func mounts(_ shares: [OutsideRunnerRequest.Share]) throws -> (
        folders: [(name: String, path: String)], inodes: [String: UInt64]
    ) {
        var inodes: [String: UInt64] = [:]
        let folders = try shares.map { share -> (name: String, path: String) in
            var (folder, inode) = try folder(for: share)
            inodes[share.name] = inode
            if share.name == "tmp" {
                try discardTemporaryCopy()
                try FileManager.default.copyItem(at: folder, to: layout.guestTemporary)
                // A link put there meanwhile is copied as one, and Tart would follow it.
                guard Self.inode(ofFolder: layout.guestTemporary) != nil else {
                    throw OutsideRunnerRequest.Refused(what: "a 'tmp' that is no folder")
                }
                folder = layout.guestTemporary
            }
            return (share.name, folder.path)
        }
        return (folders, inodes)
    }

    /// Opens `path`, an absolute one, and fails with ELOOP when any part of it is a link: `O_NOFOLLOW_ANY` on macOS,
    /// `openat2` with `RESOLVE_NO_SYMLINKS` on Linux, which fails on a kernel without it (before 5.6).
    static func openWithoutLinks(_ path: String, _ flags: Int32) -> Int32 {
        #if canImport(Darwin)
            systemOpen(path, flags | O_NOFOLLOW_ANY)
        #else
            kinhin_open_without_links(AT_FDCWD, path, flags, 0)
        #endif
    }

    func discardTemporaryCopy() throws {
        try RunDirectory.remove(layout.guestTemporary)
    }

    /// Takes away what a step left in the folders its guest could write to, and puts empty ones there. `tmp` stays: the
    /// guest had only a copy, and the runner's scripts are in it.
    ///
    /// On Linux the folders stay and are emptied (`emptyInPlace`): the runner's sandbox has each mounted on itself, and
    /// would keep the old one under a new name.
    func discardStepFolders() throws {
        #if canImport(Darwin)
            try RunDirectory.remove(layout.discarded)
            try Paths.createPrivateDirectory(layout.discarded)
            for name in OutsideRunnerRequest.shareNames.sorted() where name != "tmp" && inode(of: name) != nil {
                let folder = runnerWork.appendingPathComponent(name, isDirectory: true)
                guard rename(folder.path, layout.discarded.appendingPathComponent(name).path) == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                // The runner may have made it anew already.
                guard mkdir(folder.path, 0o700) == 0 || errno == EEXIST else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            }
            try RunDirectory.remove(layout.discarded)
        #else
            for name in OutsideRunnerRequest.shareNames.sorted() where name != "tmp" && inode(of: name) != nil {
                try emptyInPlace(name)
            }
        #endif
    }

    /// What the guest writes into `tmp` for the runner to read: the log of packing the caches. Written into the file
    /// the runner made, never to a link, and only so much of it.
    func returnLogs() {
        // No copy, or an unreadable one: the step shows no cache log.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: layout.guestTemporary.path)) ?? []
        for name in names where name.hasPrefix("cacheTeardown") && name.hasSuffix(".log") {
            let source = systemOpen(
                layout.guestTemporary.appendingPathComponent(name).path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard source >= 0 else { continue }
            defer { _ = systemClose(source) }
            var info = stat()
            guard fstat(source, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, inode(of: "tmp") != nil else {
                continue
            }
            let target = Self.openWithoutLinks(
                runnerWork.appendingPathComponent("tmp/\(name)").path, O_WRONLY | O_TRUNC | O_NONBLOCK | O_CLOEXEC)
            guard target >= 0 else { continue }
            defer { _ = systemClose(target) }
            bestEffort("outside-runner", "returning the cache log") {
                let data = try FileHandle(fileDescriptor: source, closeOnDealloc: false).read(upToCount: 4 << 20)
                try FileHandle(fileDescriptor: target, closeOnDealloc: false).write(contentsOf: data ?? Data())
            }
        }
    }
}
