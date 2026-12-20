import Foundation

/// How much of this Mac's disk a step of an outside runner may use, and the watch over it while its VM runs.
///
/// A watch and no hard cap: what a guest writes between a look and the end of its VM still reaches the disk.
struct OutsideRunnerDiskLimit: Sendable {
    /// Why a step has to end.
    enum Excess: Equatable, Sendable {
        case tooLarge(bytes: Int64, limit: Int64)
        case tooManyFiles(limit: Int)
        case lowSpace(free: Int64, floor: Int64)
        /// What cannot be measured could be any size.
        case unknown(String)

        var message: String {
            switch self {
            case .tooLarge(let bytes, let limit):
                "the step's files take at least \(Self.size(bytes)) of this Mac's disk, over the limit of "
                    + "\(Self.size(limit)) (vm.disk_gb)"
            case .tooManyFiles(let limit): "the step has more files on this Mac than the limit of \(limit)"
            case .lowSpace(let free, let floor):
                "this Mac has \(Self.size(free)) of free disk space, less than the \(Self.size(floor)) to keep "
                    + "(reserve.disk_gb)"
            case .unknown(let why): "the disk space the step uses cannot be measured: \(why)"
            }
        }

        private static func size(_ bytes: Int64) -> String {
            String(format: "%.1f GB", Double(bytes) / Double(OutsideRunnerDiskLimit.gigabyte))
        }
    }

    static let gigabyte: Int64 = 1 << 30

    /// The instance's whole directory: the shared folders and all the runner makes of what is in them.
    let folder: URL
    var use: OutsideRunnerDiskUse
    var floor: Int64
    /// The least time between two counts. A count that took longer is followed by a pause as long as itself.
    var pause: Duration = .seconds(2)
    /// How often free space is looked at. That is one call, so it does not wait for a count.
    var spacePause: Duration = .seconds(1)
    var freeSpace: @Sendable (URL) throws -> Int64 = { try Self.free(at: $0) }

    /// Why a step must not go on now; nil when it may.
    func excess() async -> Excess? { lowSpace() ?? tooMuch() }

    /// Returns once the step must end; nil when the task is cancelled before that.
    func firstExcess() async -> Excess? {
        await withTaskGroup(of: Excess?.self) { group in
            group.addTask { await repeated(every: spacePause) { lowSpace() } }
            group.addTask { await repeated(every: pause) { tooMuch() } }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private func repeated(every pause: Duration, _ look: () -> Excess?) async -> Excess? {
        while !Task.isCancelled {
            let started = ContinuousClock.now
            if let excess = look() { return Task.isCancelled ? nil : excess }
            do { try await Task.sleep(for: max(pause, ContinuousClock.now - started)) } catch { return nil }
        }
        return nil
    }

    private func tooMuch() -> Excess? {
        switch use.measure(folder) {
        case .within: nil
        case .tooLarge(let bytes): .tooLarge(bytes: bytes, limit: use.bytes)
        case .tooManyFiles: .tooManyFiles(limit: use.entries)
        case .unreadable(let why): .unknown(why)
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

    /// The larger of two figures. The fleet plans with the one that counts what macOS would clear by itself, which is 0
    /// on volumes where macOS clears nothing.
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
    /// A step may take as much of this Mac through its folders as its VM has for a disk (`vm.disk_gb`), or as much as
    /// the fleet plans for a VM where that is not set. What stays free is the fleet's own reserve.
    init(_ spec: OutsideRunner.Spec, folder: URL) {
        let limit = ResourceProbe.effectiveDiskPerVMGB(diskGB: spec.diskGB, runtime: .tart)
        let floor = spec.reserveDiskGB ?? KinhinConfig.Reserve.default.diskGB
        self.init(
            folder: folder, use: OutsideRunnerDiskUse(bytes: Int64(limit) * Self.gigabyte),
            floor: Int64(floor) * Self.gigabyte)
    }
}
