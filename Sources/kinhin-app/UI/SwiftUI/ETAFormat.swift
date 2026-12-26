import Foundation

/// Formatting for the app's ETA labels on queued jobs, running jobs and steps.
enum ETAFormat {
    /// "≈ 48s left": the estimated remaining time or finish time for a job or step.
    static func remaining(_ seconds: Double) -> String {
        String(
            localized: "≈ \(AppFormat.duration(max(0, seconds))) left", bundle: .l10n,
            comment: "Estimated time left for a queued, pending, or running job or step; %@ is the formatted duration")
    }
}
