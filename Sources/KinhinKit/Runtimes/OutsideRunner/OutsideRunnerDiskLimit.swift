import Foundation

/// How much of the host's disk a step of an outside runner may use, and the watch over it while its VM runs.
///
/// The limit itself is the instance's own disk (`OutsideRunnerVolume`): a write past it fails. What is watched is what
/// that disk cannot answer: that the host keeps its reserve free, since the disk takes its space as it is written, and
/// that the disk is still mounted, since without it the folders would be on the host's own disk.
struct OutsideRunnerDiskLimit: Sendable {
    /// Why a step has to end.
    enum Excess: Equatable, Sendable {
        case lowSpace(free: Int64, floor: Int64)
        case unmounted(limit: Int64)
        /// What cannot be measured could be any size.
        case unknown(String)

        var message: String { message(isMacOSHost: HostPlatform.hasMacRuntimes) }

        /// "this Mac" on macOS, "this Linux host" on Linux.
        func message(isMacOSHost: Bool) -> String {
            switch self {
            case .lowSpace(let free, let floor):
                "this \(HostPlatform.noun(isMacOSHost: isMacOSHost)) has \(OutsideRunnerDiskLimit.size(free)) of free "
                    + "disk space, less than the \(OutsideRunnerDiskLimit.size(floor)) to keep (reserve.disk_gb)"
            case .unmounted(let limit):
                "the step's disk of \(OutsideRunnerDiskLimit.size(limit)) (vm.disk_gb) is no longer mounted"
            case .unknown(let why): "the disk space the step uses cannot be measured: \(why)"
            }
        }
    }

    static let gigabyte: Int64 = 1 << 30

    /// The instance's directory, on the host's own disk.
    let folder: URL
    /// Where the instance's disk is mounted.
    let volume: URL
    /// The size of the instance's disk.
    var limit: Int64
    var floor: Int64
    /// How often it looks. Each look is two calls, and counts no files.
    var pause: Duration = .seconds(1)
    var freeSpace: @Sendable (URL) throws -> Int64 = { try Self.free(at: $0) }
    /// What is left on the instance's disk; nil when it is not mounted.
    var volumeSpace: @Sendable (_ volume: URL, _ folder: URL) throws -> Int64? = {
        try OutsideRunnerVolume.available(at: $0, below: $1)
    }

    /// Why a step must not go on now; nil when it may.
    func excess() async -> Excess? { lowSpace() ?? unmounted() }

    /// Returns once the step must end; nil when the task is cancelled before that.
    func firstExcess() async -> Excess? {
        while !Task.isCancelled {
            if let excess = await excess() { return Task.isCancelled ? nil : excess }
            do { try await Task.sleep(for: pause) } catch { return nil }
        }
        return nil
    }

    /// What to tell a step whose command failed with its disk full: it wrote as much as the limit lets it. nil while
    /// there is room, or when that cannot be told.
    func fullMessage(isMacOSHost: Bool = HostPlatform.hasMacRuntimes) -> String? {
        // Unmounted or unreadable: the watch ends the step for that.
        guard let left = try? volumeSpace(volume, folder), left < OutsideRunnerVolume.fullMargin else {
            return nil
        }
        return "kinhin: the step's folders on this \(HostPlatform.noun(isMacOSHost: isMacOSHost)) are full: together "
            + "they hold at most \(Self.size(limit)) (vm.disk_gb)\n"
    }

    private func unmounted() -> Excess? {
        do {
            return try volumeSpace(volume, folder) == nil ? .unmounted(limit: limit) : nil
        } catch {
            return .unknown(error.localizedDescription)
        }
    }

    private func lowSpace() -> Excess? {
        do {
            let free = try freeSpace(folder)
            return free < floor ? .lowSpace(free: free, floor: floor) : nil
        } catch {
            return .unknown(error.localizedDescription)
        }
    }

    static func size(_ bytes: Int64) -> String {
        String(format: "%.1f GB", Double(bytes) / Double(gigabyte))
    }

    /// The larger of two figures on macOS. The fleet plans with the one that counts what macOS would clear by itself,
    /// which is 0 on volumes where macOS clears nothing. On Linux what the user may still write.
    static func free(at folder: URL) throws -> Int64 {
        #if canImport(Darwin)
            // A URL remembers its values, so a new one each time.
            let values = try URL(fileURLWithPath: folder.path).resourceValues(forKeys: [
                .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
            ])
            guard let plain = values.volumeAvailableCapacity else { throw CocoaError(.fileReadUnknown) }
            return max(Int64(plain), values.volumeAvailableCapacityForImportantUsage ?? 0)
        #else
            let attributes = try FileManager.default.attributesOfFileSystem(forPath: folder.path)
            guard let free = attributes[.systemFreeSize] as? NSNumber else { throw CocoaError(.fileReadUnknown) }
            return free.int64Value
        #endif
    }
}

extension OutsideRunnerDiskLimit {
    /// A step may take as much of the host through its folders as its VM has for a disk (`vm.disk_gb`), or as much as
    /// the fleet plans for a VM where that is not set. What stays free is the fleet's own reserve.
    init(_ spec: OutsideRunner.Spec, layout: OutsideRunnerLayout) {
        let floor = spec.reserveDiskGB ?? KinhinConfig.Reserve.default.diskGB
        let limit = ResourceProbe.effectiveDiskPerVMGB(
            diskGB: spec.diskGB, runtime: StepEnvironments.kind(of: spec).runtime)
        self.init(
            folder: layout.root, volume: layout.volume, limit: Int64(limit) * Self.gigabyte,
            floor: Int64(floor) * Self.gigabyte)
    }
}
