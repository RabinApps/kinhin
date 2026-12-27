import Foundation

extension ConfigLoader {
    /// `eta:`: the datastore and estimator settings. Every key is optional;
    /// defaults come from `EtaConfig.default`.
    static func parseEta(_ partial: PartialConfig.PartialEta) throws -> KinhinConfig.EtaConfig {
        var eta = KinhinConfig.EtaConfig.default
        if let enabled = partial.enabled { eta.enabled = enabled }
        if let days = partial.lookbackDays {
            let range = 1...365
            guard range.contains(days) else {
                throw ConfigError.invalid(
                    "eta.lookback_days must be between \(range.lowerBound) and \(range.upperBound), got \(days)")
            }
            eta.lookbackDays = days
        }
        if let max = partial.maxSamples {
            let range = 10...10_000
            guard range.contains(max) else {
                throw ConfigError.invalid(
                    "eta.max_samples must be between \(range.lowerBound) and \(range.upperBound), got \(max)")
            }
            eta.maxSamples = max
        }
        if let min = partial.minSamples {
            let range = 1...500
            guard range.contains(min) else {
                throw ConfigError.invalid(
                    "eta.min_samples must be between \(range.lowerBound) and \(range.upperBound), got \(min)")
            }
            eta.minSamples = min
        }
        if eta.maxSamples < eta.minSamples {
            throw ConfigError.invalid(
                "eta.max_samples (\(eta.maxSamples)) must be >= eta.min_samples (\(eta.minSamples))")
        }
        return eta
    }
}
