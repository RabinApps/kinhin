import Foundation

/// The instance's own disk: a sparse APFS disk image a little smaller than `vm.disk_gb`, mounted at `layout.volume`.
///
/// Every folder a guest or the runner can write to is on it, so a write past the limit fails with "No space left on
/// device" instead of reaching this Mac's disk, however fast or short the step. The image file takes only what was
/// written, and with its own overhead never more than the limit. It does not give back what is deleted on it while it
/// is mounted, so it keeps the size of the instance's fullest step until the instance ends.
///
/// The helper makes it anew at each start and removes it when it ends. `OutsideRunner.stop` and the removal of an
/// instance remove it too, for a helper that was killed. The runner's sandbox can neither unmount it nor reach the image.
struct OutsideRunnerVolume: Sendable {
    let layout: OutsideRunnerLayout
    var shell: any ShellRunning = Shell()

    /// How often `create` tries to make and mount the disk, and the pause between tries.
    var attempts = 3
    var retryDelay: Duration = .seconds(1)

    static let hdiutil = "/usr/bin/hdiutil"
    /// Less than this left on the disk is a full disk. APFS keeps about 34 MB to itself on a full one, at every size
    /// tried from 1 to 50 GB.
    static let fullMargin: Int64 = 128 << 20

    /// What the image's own maps and bands take beyond the disk's size: a full 300 MB disk's image measured 4 MB more
    /// than 300 MB. The disk is made this much smaller than the limit, so that the image file stays within it.
    static func margin(for limit: Int64) -> Int64 { limit / 64 + (16 << 20) }

    /// A new, empty disk whose image takes at most `limit` bytes of this Mac when full, mounted. What an earlier one held
    /// is gone.
    func create(limit: Int64) async throws {
        let bytes = limit - Self.margin(for: limit)
        try await remove()
        // What was written into the folder while nothing was mounted on it.
        try RunDirectory.remove(layout.volume)
        try Paths.createPrivateDirectory(layout.volume)
        // Read-only while nothing is mounted on it, so that nothing lands on this Mac's disk through it: the runner may
        // write below it, and could not make it writable again.
        guard chmod(layout.volume.path, 0o500) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        // hdiutil now and then exits 1 on a busy Mac and passes when asked again, so a failed try is undone and repeated.
        // Not `-quiet`: it hides hdiutil's own error, and a failure then says only "exit 1".
        for attempt in 1...max(1, attempts) {
            do {
                try await hdiutil(
                    [
                        "create", "-size", "\(bytes >> 20)m", "-type", "SPARSE", "-fs", "APFS", "-volname",
                        "kinhin-\(layout.root.lastPathComponent)", layout.image.path,
                    ], "making the runner's disk")
                try await hdiutil(
                    [
                        "attach", "-nobrowse", "-noautoopen", "-noverify", "-owners", "on", "-mountpoint",
                        layout.volume.path, layout.image.path,
                    ], "mounting the runner's disk")
                break
            } catch let error as TartError where attempt < attempts {
                Log.warn(layout.root.lastPathComponent, "\(error.localizedDescription); trying again")
                try await remove()
                try await Task.sleep(for: retryDelay)
            }
        }
        guard try Self.available(at: layout.volume, below: layout.root) != nil else {
            throw unavailable("its disk was not mounted")
        }
        guard chmod(layout.volume.path, 0o700) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }

    /// Unmounts the disk and deletes it. Nothing when there is none.
    func remove() async throws {
        try await detach()
        try RunDirectory.remove(layout.image)
    }

    /// Detaches the image wherever it is attached, also when only its volume was unmounted, and whatever is mounted at
    /// `volume`. Throws unless both are gone afterwards.
    func detach() async throws {
        for device in try await attachments() {
            try await detach(device)
        }
        if try Self.available(at: layout.volume, below: layout.root) != nil {
            try await detach(layout.volume.path)
        }
        guard try await attachments().isEmpty, try Self.available(at: layout.volume, below: layout.root) == nil else {
            throw unavailable("its disk could not be unmounted")
        }
    }

    private func detach(_ target: String) async throws {
        // A file the runner's processes still had open keeps it busy for a moment.
        if try await shell.run([Self.hdiutil, "detach", "-quiet", target], cwd: nil, timeout: 60).succeeded { return }
        _ = try await shell.run([Self.hdiutil, "detach", "-quiet", "-force", target], cwd: nil, timeout: 60)
    }

    /// The whole-disk device of each attachment of the image.
    func attachments() async throws -> [String] {
        let result = try await shell.run([Self.hdiutil, "info", "-plist"], cwd: nil, timeout: 60)
        guard result.succeeded else { throw unavailable("hdiutil info failed: \(result.failureExcerpt)") }
        return try Self.devices(of: layout.image, inInfo: Data(result.stdout.utf8))
    }

    /// From `hdiutil info -plist`: the first entity of an image is its whole disk, and detaching it detaches the rest.
    static func devices(of image: URL, inInfo plist: Data) throws -> [String] {
        guard
            let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any],
            let images = info["images"] as? [[String: Any]]
        else { throw TartError.outsideRunnerUnavailable(vm: image.path, reason: "hdiutil info said nothing readable") }
        let wanted = Set([image.path, OutsideRunnerLayout.resolved(image)?.path].compactMap { $0 })
        return images.compactMap { attached in
            guard let path = attached["image-path"] as? String, wanted.contains(path),
                let entities = attached["system-entities"] as? [[String: Any]]
            else { return nil }
            return entities.compactMap { $0["dev-entry"] as? String }.first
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

    private func hdiutil(_ arguments: [String], _ what: String) async throws {
        let result = try await shell.run([Self.hdiutil] + arguments, cwd: nil, timeout: 120)
        guard result.succeeded else { throw unavailable("\(what) failed: \(result.failureExcerpt)") }
    }

    private func unavailable(_ reason: String) -> TartError {
        TartError.outsideRunnerUnavailable(vm: layout.root.lastPathComponent, reason: reason)
    }
}
