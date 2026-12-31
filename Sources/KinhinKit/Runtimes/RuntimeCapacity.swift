import Foundation

// MARK: - Weighted capacity partition

/// Splits the host's usable budget between runtimes by configured weights.
/// The default runtime receives the remainder when weights sum below 1.
enum RuntimeCapacity {
    struct Partition: Sendable, Equatable {
        /// Per-runtime caps (in VMs/containers of that runtime's shape).
        let caps: [RuntimeID: Int]
        /// Human summary for status/doctor lines.
        let summary: String
    }

    /// CPU and memory: a runtime's share of the host, or one instance's shape.
    struct Budget: Sendable, Equatable {
        var cpu: Int
        var memoryGB: Int

        /// How many instances of `cpu` cores and `memoryGB` fit (0 for a shape without CPU).
        func count(cpu shapeCPU: Int, memoryGB shapeMemory: Int) -> Int {
            guard shapeCPU > 0 else { return 0 }
            return max(0, min(cpu / shapeCPU, shapeMemory > 0 ? memoryGB / shapeMemory : Int.max))
        }
    }

    /// Each weighted runtime's share of the usable host (rounded down), and the remainder for the default runtime.
    static func shares(
        hostUsableCPU: Int, hostUsableMemoryGB: Int, weights: [String: Double], defaultRuntime: RuntimeID
    ) -> [RuntimeID: Budget] {
        var shares: [RuntimeID: Budget] = [:]
        var allocatedCPU = 0
        var allocatedMem = 0
        for (name, weight) in weights.sorted(by: { $0.key < $1.key }) {
            guard let runtime = RuntimeID(rawValue: name), name != defaultRuntime.rawValue else { continue }
            let cpuShare = Int((Double(hostUsableCPU) * weight).rounded(.down))
            let memShare = Int((Double(hostUsableMemoryGB) * weight).rounded(.down))
            shares[runtime] = Budget(cpu: cpuShare, memoryGB: memShare)
            allocatedCPU += cpuShare
            allocatedMem += memShare
        }
        // Default runtime gets the remainder.
        shares[defaultRuntime] = Budget(
            cpu: max(0, hostUsableCPU - allocatedCPU), memoryGB: max(0, hostUsableMemoryGB - allocatedMem))
        return shares
    }

    static func partition(
        hostUsableCPU: Int,
        hostUsableMemoryGB: Int,
        weights: [String: Double],
        defaultRuntime: RuntimeID,
        shape: (RuntimeID) -> (cpu: Int, memoryGB: Int)
    ) -> Partition {
        let split = shares(
            hostUsableCPU: hostUsableCPU, hostUsableMemoryGB: hostUsableMemoryGB, weights: weights,
            defaultRuntime: defaultRuntime)
        var caps: [RuntimeID: Int] = [:]
        for (runtime, share) in split {
            let shapeFor = shape(runtime)
            caps[runtime] = share.count(cpu: shapeFor.cpu, memoryGB: shapeFor.memoryGB)
        }

        let summary = caps.keys.sorted { $0.rawValue < $1.rawValue }
            .map { "\($0.rawValue): \(caps[$0] ?? 0)" }
            .joined(separator: " · ")
        return Partition(caps: caps, summary: summary.isEmpty ? "none" : summary)
    }
}
