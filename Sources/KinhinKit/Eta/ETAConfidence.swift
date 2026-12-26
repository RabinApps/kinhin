import Foundation

// MARK: - ETA confidence

/// How much to trust a queue-clear ETA estimate, computed from three signals:
/// the spread of the finished-job durations, how recent the newest sample is,
/// and whether the sample runtimes match the queued work. The weakest signal
/// decides the level.
public enum ETAConfidence: String, Codable, Sendable, Equatable, CaseIterable {
    case low
    case medium
    case high

    private var rank: Int {
        switch self {
        case .low: 0
        case .medium: 1
        case .high: 2
        }
    }

    /// The weakest of the given levels. No level is `.low`.
    static func combine(_ levels: [ETAConfidence]) -> ETAConfidence {
        levels.min(by: { $0.rank < $1.rank }) ?? .low
    }

    /// Confidence from all three signals.
    static func compute(
        durations: [Double],
        latestSampleAt: Date?,
        lookbackDays: Int,
        unknownRuntimeSamples: Int,
        fallbackRuntimes: Set<String>,
        now: Date = Date()
    ) -> ETAConfidence {
        combine([
            spread(durations),
            recency(latestSampleAt: latestSampleAt, lookbackDays: lookbackDays, now: now),
            runtimeMix(
                unknownSamples: unknownRuntimeSamples, totalSamples: durations.count,
                fallbackRuntimes: fallbackRuntimes),
        ])
    }

    /// Confidence from the duration spread: the interquartile range over the
    /// median. Above 0.75 is low, above 0.35 is medium, otherwise high. Fewer
    /// than two samples (or a non-positive median) has no measurable spread
    /// and is low.
    static func spread(_ durations: [Double]) -> ETAConfidence {
        guard durations.count >= 2 else { return .low }
        let sorted = durations.sorted()
        let center = median(sorted)
        guard center > 0 else { return .low }
        let lower = median(Array(sorted[..<(sorted.count / 2)]))
        let upper = median(Array(sorted[((sorted.count + 1) / 2)...]))
        let ratio = (upper - lower) / center
        if ratio > 0.75 { return .low }
        if ratio > 0.35 { return .medium }
        return .high
    }

    /// Confidence from the newest sample's age against the lookback window.
    /// Older than half the window is low, older than a quarter is medium,
    /// otherwise high. No sample at all is low.
    static func recency(latestSampleAt: Date?, lookbackDays: Int, now: Date = Date()) -> ETAConfidence {
        guard let latestSampleAt else { return .low }
        guard lookbackDays > 0 else { return .high }
        let window = Double(lookbackDays)
        let ageDays = max(0, now.timeIntervalSince(latestSampleAt)) / 86400
        if ageDays > 0.5 * window { return .low }
        if ageDays > 0.25 * window { return .medium }
        return .high
    }

    /// Confidence from the runtime mix: more than a quarter of the samples
    /// with an unknown runtime is low; any unknown-runtime sample or any
    /// queued runtime that falls back to the overall mean is medium;
    /// otherwise high. No samples at all is low.
    static func runtimeMix(
        unknownSamples: Int, totalSamples: Int, fallbackRuntimes: Set<String>
    ) -> ETAConfidence {
        guard totalSamples > 0 else { return .low }
        let unknownFraction = Double(unknownSamples) / Double(totalSamples)
        if unknownFraction > 0.25 { return .low }
        if unknownFraction > 0 || !fallbackRuntimes.isEmpty { return .medium }
        return .high
    }

    private static func median(_ sorted: [Double]) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }
}
