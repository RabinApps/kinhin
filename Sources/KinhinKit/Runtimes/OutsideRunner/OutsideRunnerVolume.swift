import Foundation

/// The instance's own disk: a sparse disk image a little smaller than `vm.disk_gb`, mounted at `layout.volume`. On
/// macOS it is an APFS image that `hdiutil` attaches (`+HDIUtil`), on Linux an ext4 image that `fuse2fs` mounts as this
/// user (`+Fuse2fs`).
///
/// Every folder a guest or the runner can write to is on it, so a write past the limit fails with "No space left on
/// device" instead of reaching the host's disk, however fast or short the step. The image file takes only what was
/// written, and with its own overhead never more than the limit. It does not give back what is deleted on it while it
/// is mounted, so it keeps the size of the instance's fullest step until the instance ends.
///
/// The helper makes it anew at each start and removes it when it ends. `OutsideRunner.stop` and the removal of an
/// instance remove it too, for a helper that was killed. The runner's sandbox can neither unmount it nor reach the image.
struct OutsideRunnerVolume: Sendable {
    let layout: OutsideRunnerLayout
    var shell: any ShellRunning = Shell()
    /// Which kind of disk: the host's own, unless a test asks for the other.
    var host: HostOS = .current
    /// The mount table of this process's mount namespace, on Linux.
    var mountInfo: @Sendable () throws -> String = {
        try String(contentsOfFile: "/proc/self/mountinfo", encoding: .utf8)
    }

    /// How often `create` tries to make and mount the disk, and the pause between tries.
    var attempts = 3
    var retryDelay: Duration = .seconds(1)

    /// Less than this left on the disk is a full disk. APFS keeps about 34 MB to itself on a full one, at every size
    /// tried from 1 to 50 GB; ext4 made without reserved blocks keeps nothing.
    static let fullMargin: Int64 = 128 << 20

    /// A new, empty disk whose image takes at most `limit` bytes of the host when full, mounted. What an earlier one
    /// held is gone.
    func create(limit: Int64) async throws {
        switch host {
        case .macOS: try await createImage(limit: limit)
        case .linux: try await createExt4(limit: limit)
        }
    }

    /// Unmounts the disk and deletes it. Nothing when there is none.
    func remove() async throws {
        try await detach()
        try RunDirectory.remove(layout.image)
    }

    /// Unmounts the image wherever it is mounted, and whatever is mounted at `volume`. Throws unless both are gone
    /// afterwards.
    func detach() async throws {
        switch host {
        case .macOS: try await detachImage()
        case .linux: try await unmountExt4()
        }
    }

    /// Where the image is attached: the whole-disk device of each attachment on macOS, each mount point on Linux.
    func attachments() async throws -> [String] {
        switch host {
        case .macOS: try await imageAttachments()
        case .linux: try ext4MountPoints()
        }
    }

    /// What is left on the disk mounted at `volume`; nil when nothing is mounted there: it is missing, or a folder on
    /// the same disk as `root`.
    static func available(at volume: URL, below root: URL) throws -> Int64? {
        var mounted = stat()
        var parent = stat()
        guard lstat(volume.path, &mounted) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        guard lstat(root.path, &parent) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        guard mounted.st_dev != parent.st_dev else { return nil }
        #if canImport(Darwin)
            var space = statfs()
            guard statfs(volume.path, &space) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            return Int64(space.f_bavail) * Int64(space.f_bsize)
        #else
            let attributes = try FileManager.default.attributesOfFileSystem(forPath: volume.path)
            guard let free = attributes[.systemFreeSize] as? NSNumber else { throw CocoaError(.fileReadUnknown) }
            return free.int64Value
        #endif
    }

    func unavailable(_ reason: String) -> TartError {
        TartError.outsideRunnerUnavailable(vm: layout.root.lastPathComponent, reason: reason)
    }
}
