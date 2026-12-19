import Foundation

// MARK: - ETA config model

extension KinhinConfig {
    /// Settings for the shared ETA datastore and estimator.
    public struct EtaConfig: Sendable, Equatable {
        /// Whether the ETA store is active.
        public var enabled: Bool
        /// Days back to sample finished jobs for the ETA distribution.
        public var lookbackDays: Int
        /// Maximum finished-job samples to keep.
        public var maxSamples: Int
        /// Minimum samples before the store reports a usable ETA.
        public var minSamples: Int

        public init(
            enabled: Bool,
            lookbackDays: Int,
            maxSamples: Int,
            minSamples: Int
        ) {
            self.enabled = enabled
            self.lookbackDays = lookbackDays
            self.maxSamples = maxSamples
            self.minSamples = minSamples
        }

        public static let `default` = EtaConfig(
            enabled: false,
            lookbackDays: 30,
            maxSamples: 2000,
            minSamples: 20
        )
    }
}
