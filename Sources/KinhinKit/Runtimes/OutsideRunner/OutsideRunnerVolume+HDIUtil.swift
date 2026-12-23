import Foundation

/// The disk on macOS: a sparse APFS disk image, made and mounted with `hdiutil`.
extension OutsideRunnerVolume {
    static let hdiutil = "/usr/bin/hdiutil"

    /// What the image's own maps and bands take beyond the disk's size: a full 300 MB disk's image measured 4 MB more
    /// than 300 MB. The disk is made this much smaller than the limit, so that the image file stays within it.
    static func margin(for limit: Int64) -> Int64 { limit / 64 + (16 << 20) }

    /// A new, empty disk whose image takes at most `limit` bytes of this Mac when full, mounted. What an earlier one held
    /// is gone.
    func createImage(limit: Int64) async throws {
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

    /// Detaches the image wherever it is attached, also when only its volume was unmounted, and whatever is mounted at
    /// `volume`. Throws unless both are gone afterwards.
    func detachImage() async throws {
        for device in try await imageAttachments() {
            try await detach(device)
        }
        if try Self.available(at: layout.volume, below: layout.root) != nil {
            try await detach(layout.volume.path)
        }
        guard try await imageAttachments().isEmpty, try Self.available(at: layout.volume, below: layout.root) == nil
        else {
            throw unavailable("its disk could not be unmounted")
        }
    }

    private func detach(_ target: String) async throws {
        // A file the runner's processes still had open keeps it busy for a moment.
        if try await shell.run([Self.hdiutil, "detach", "-quiet", target], cwd: nil, timeout: 60).succeeded { return }
        _ = try await shell.run([Self.hdiutil, "detach", "-quiet", "-force", target], cwd: nil, timeout: 60)
    }

    /// The whole-disk device of each attachment of the image.
    func imageAttachments() async throws -> [String] {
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

    private func hdiutil(_ arguments: [String], _ what: String) async throws {
        let result = try await shell.run([Self.hdiutil] + arguments, cwd: nil, timeout: 120)
        guard result.succeeded else { throw unavailable("\(what) failed: \(result.failureExcerpt)") }
    }
}
