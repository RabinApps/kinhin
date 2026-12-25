import Foundation

// MARK: - ETA config (all-optional partial for precise validation errors)

extension PartialConfig {
    public struct PartialEta: Decodable {
        /// Whether the ETA store is active. When off, the daemon answers ETA
        /// calls with an empty store and the CLI reports nothing.
        var enabled: Bool?
        /// How many days back to sample finished jobs when building the ETA
        /// distribution. Bounded above so a stale config does not ask SQLite
        /// for years of history.
        var lookbackDays: Int?
        /// Maximum finished-job samples to keep in the ETA distribution. When
        /// the store has more, the oldest are dropped during rebuild.
        var maxSamples: Int?
        /// Minimum samples needed before the store reports a usable ETA. Below
        /// this, the queue-clear ETA is absent (not zero).
        var minSamples: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled
            case lookbackDays = "lookback_days"
            case maxSamples = "max_samples"
            case minSamples = "min_samples"
        }
    }
}
