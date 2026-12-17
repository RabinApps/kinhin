import Foundation
import KinhinKit

/// The Fleet tab's "Queue-clear ETA" card, built from the daemon's ETA store status.
/// Off, empty and building show one explanatory line; ready shows the queue-clear estimate
/// and the job-duration summary. Nil when the backend has no ETA status to show.
struct FleetETACardInfo: Equatable {
    enum State: Equatable {
        case off
        case empty
        case building
        case ready
    }

    let state: State
    /// The card's subtitle (the store state or the sample window).
    let subtitle: String
    /// The ready or building headline; nil for off and empty.
    let headline: String?
    /// The supporting line under the headline; nil when there is nothing to add.
    let hint: String?
    /// The confidence indicator for a ready estimate ("Low confidence" and so on);
    /// nil when the estimate has no confidence level.
    let confidence: String?
    /// The body sentence for off and empty; nil when the card uses a headline.
    let body: String?

    init?(status: ETAStatus?) {
        guard let status else { return nil }
        guard status.enabled else {
            state = .off
            subtitle = String(
                localized: "Off", bundle: .l10n,
                comment: "Fleet ETA card subtitle when eta.enabled is false")
            headline = nil
            hint = nil
            confidence = nil
            body = String(
                localized: "Set eta.enabled: true in config.yaml to record finished-job timings.", bundle: .l10n,
                comment: "Fleet ETA card body when ETA is off; eta.enabled and config.yaml stay verbatim")
            return
        }
        if let clear = status.queueClear {
            state = .ready
            let samples = clear.samples
            if let lookbackDays = status.lookbackDays {
                subtitle = String(
                    localized: "From \(samples) finished jobs · last \(lookbackDays) days", bundle: .l10n,
                    comment:
                        "Fleet ETA card subtitle when an estimate is ready; plural by finished-job count; %lld is the sample count, then the lookback window in days"
                )
            } else {
                subtitle = String(
                    localized: "From \(samples) finished jobs", bundle: .l10n,
                    comment: "Fleet ETA card subtitle when an estimate is ready; plural by finished-job count")
            }
            if let estimate = clear.estimatedClearSeconds {
                headline = String(
                    localized: "≈ \(AppFormat.duration(estimate)) to clear \(clear.queueDepth) queued jobs",
                    bundle: .l10n,
                    comment:
                        "Fleet ETA card headline; plural by queued job count; %@ is the formatted duration, %lld the queued jobs"
                )
            } else {
                headline = String(
                    localized: "Queue is empty — nothing to clear", bundle: .l10n,
                    comment: "Fleet ETA card headline when the queue has no jobs to clear")
            }
            let mean = clear.typicalDurationSeconds.map { AppFormat.duration($0) }
            let median = clear.medianDurationSeconds.map { AppFormat.duration($0) }
            let jobSlots = clear.effectiveJobCapacity
            switch (mean, median, jobSlots > 0) {
            case let (mean?, median?, true):
                hint = String(
                    localized: "Mean \(mean) · median \(median) · \(jobSlots) job slots", bundle: .l10n,
                    comment:
                        "Fleet ETA card job-duration summary; plural by job slots; %@ are formatted durations, %lld the concurrent job slots"
                )
            case let (mean?, median?, false):
                hint = String(
                    localized: "Mean \(mean) · median \(median)", bundle: .l10n,
                    comment: "Fleet ETA card job-duration summary; %@ are formatted durations")
            case (_, _, true):
                hint = String(
                    localized: "\(jobSlots) job slots", bundle: .l10n,
                    comment: "Fleet ETA card job-duration summary; plural by job slots")
            default:
                hint = nil
            }
            confidence = clear.confidence.map(Self.confidenceLabel)
            body = nil
            return
        }
        let samples = status.samples
        if samples == 0 || (samples == nil && !status.storeBuilt) {
            state = .empty
            subtitle = String(
                localized: "Store empty", bundle: .l10n,
                comment: "Fleet ETA card subtitle when the enabled store has no finished-job samples")
            headline = nil
            hint = nil
            confidence = nil
            body = String(
                localized: "No finished jobs recorded yet. Timings appear as jobs finish.", bundle: .l10n,
                comment: "Fleet ETA card body when the enabled ETA store is empty")
            return
        }
        state = .building
        subtitle = String(
            localized: "Building samples", bundle: .l10n,
            comment: "Fleet ETA card subtitle while the store has fewer samples than min_samples")
        confidence = nil
        if let samples, let minSamples = status.minSamples {
            headline = String(
                localized: "\(samples) of \(minSamples) finished jobs recorded", bundle: .l10n,
                comment:
                    "Fleet ETA card building headline; plural by finished-job count; %lld is recorded samples, then min_samples"
            )
            hint = String(
                localized: "The estimate appears once \(minSamples) finished jobs are recorded.", bundle: .l10n,
                comment: "Fleet ETA card hint while building samples; plural by finished-job count")
        } else if let samples {
            headline = String(
                localized: "\(samples) finished jobs recorded", bundle: .l10n,
                comment: "Fleet ETA card building headline without a known minimum; plural by finished-job count")
            hint = String(
                localized: "The estimate appears once enough finished jobs are recorded.", bundle: .l10n,
                comment: "Fleet ETA card hint while building samples when the daemon does not report min_samples")
        } else {
            headline = nil
            hint = String(
                localized: "The estimate appears once enough finished jobs are recorded.", bundle: .l10n,
                comment: "Fleet ETA card hint while building samples when the daemon does not report the sample count")
        }
        body = nil
    }

    private static func confidenceLabel(_ level: ETAConfidence) -> String {
        switch level {
        case .low:
            return String(
                localized: "Low confidence", bundle: .l10n,
                comment: "Fleet ETA card confidence indicator when the queue-clear estimate has low confidence")
        case .medium:
            return String(
                localized: "Medium confidence", bundle: .l10n,
                comment: "Fleet ETA card confidence indicator when the queue-clear estimate has medium confidence")
        case .high:
            return String(
                localized: "High confidence", bundle: .l10n,
                comment: "Fleet ETA card confidence indicator when the queue-clear estimate has high confidence")
        }
    }
}
