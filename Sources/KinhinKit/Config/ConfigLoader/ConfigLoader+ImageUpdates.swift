import Foundation

extension PartialConfig {
    /// `image_updates:` as written in the file, every key optional.
    struct PartialImageUpdates: Decodable {
        var mode: String?
        var checkIntervalHours: Int?
        var quietMinutes: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case mode
            case checkIntervalHours = "check_interval_hours"
            case quietMinutes = "quiet_minutes"
        }
    }
}

// MARK: - Image updates

extension ConfigLoader {
    /// `image_updates:`: every key optional, defaults from `ImageUpdatesConfig`.
    static func parseImageUpdates(_ partial: PartialConfig.PartialImageUpdates) throws
        -> KinhinConfig.ImageUpdatesConfig
    {
        typealias Updates = KinhinConfig.ImageUpdatesConfig
        var updates = Updates.default
        if let raw = partial.mode { updates.mode = try parseImageUpdateMode(raw, key: "image_updates.mode") }
        if let hours = partial.checkIntervalHours {
            let range = Updates.checkIntervalHoursRange
            guard range.contains(hours) else {
                throw ConfigError.invalid(
                    "image_updates.check_interval_hours must be between \(range.lowerBound) and \(range.upperBound), "
                        + "got \(hours)")
            }
            updates.checkIntervalHours = hours
        }
        if let minutes = partial.quietMinutes {
            let range = Updates.quietMinutesRange
            guard range.contains(minutes) else {
                throw ConfigError.invalid(
                    "image_updates.quiet_minutes must be between \(range.lowerBound) and \(range.upperBound), "
                        + "got \(minutes)")
            }
            updates.quietMinutes = minutes
        }
        return updates
    }

    /// One update mode: `off`, `notify`, `approve` or `auto`. `key` is its path in the error message.
    static func parseImageUpdateMode(_ raw: String, key: String) throws -> ImageUpdateMode {
        guard let mode = ImageUpdateMode(rawValue: raw) else {
            let known = ImageUpdateMode.allCases.map(\.rawValue).joined(separator: ", ")
            throw ConfigError.invalid("\(key) must be one of \(known), got '\(raw)'")
        }
        return mode
    }
}
