import Foundation

// ScalePlan — which warm VMs are recycled.
extension ScalePlan {
    /// A warm VM whose pool is off or was removed (its images: entry dropped or renamed) serves nothing and holds
    /// a slot, so it is recycled at once rather than at `warmMaxAge`; so is one booted at another size.
    static func isStale(warm record: VMRecord, input: Input) -> Bool {
        input.now.timeIntervalSince(record.createdAt) > input.warmMaxAge
            || (input.warmPool[record.image ?? ""] ?? 0) == 0
            || isResized(record, shape: input.warmShape)
    }

    static func isResized(_ record: VMRecord, shape: RuntimeCapacity.Budget?) -> Bool {
        guard let shape, let cpus = record.cpus, let memoryGB = record.memoryGB else { return false }
        return cpus != shape.cpu || memoryGB != shape.memoryGB
    }
}
