import Foundation

/// Tells a host that stays busy from one that spikes: a resource counts as under pressure only after it has
/// been over `threshold` percent for `window` seconds in a row. Pure, so the window is unit-tested with a
/// fake clock. A sample with no reading (the first CPU sample has no tick delta) leaves that resource's
/// window as it was.
public struct HostPressureWindow: Sendable, Equatable {
    public enum Resource: String, Sendable, CaseIterable {
        case cpu
        case memory
    }

    /// Percent of the machine (0–100) above which a resource is under pressure.
    public static let defaultThreshold: Double = 90
    /// Seconds a resource must stay over the threshold before it counts as pressure.
    public static let defaultWindow: TimeInterval = 300

    public let threshold: Double
    public let window: TimeInterval
    /// When each resource first went over the threshold in the current run of high samples.
    private(set) public var overSince: [Resource: Date] = [:]
    /// The resources that were sustained over the threshold at the last sample (nil samples leave it as it was).
    private(set) public var sustained: Set<Resource> = []

    public init(threshold: Double = defaultThreshold, window: TimeInterval = defaultWindow) {
        self.threshold = threshold
        self.window = window
    }

    /// Records one host sample and returns the resources that have now been over the threshold for the whole
    /// window. A nil sample changes nothing.
    public mutating func record(_ usage: HostUsage?, now: Date) -> Set<Resource> {
        guard let usage else { return sustained }
        var readings: [Resource: Double] = [:]
        if let cpu = usage.cpuPercent { readings[.cpu] = cpu }
        if usage.memoryTotalGB > 0 {
            readings[.memory] = usage.memoryUsedGB / usage.memoryTotalGB * 100
        }
        var current: Set<Resource> = []
        for (resource, percent) in readings {
            guard percent >= threshold else {
                overSince[resource] = nil
                continue
            }
            let start = overSince[resource] ?? now
            overSince[resource] = start
            if now.timeIntervalSince(start) >= window { current.insert(resource) }
        }
        self.sustained = current
        return current
    }
}
