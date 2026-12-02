import Foundation

/// What kinhin does when the registry serves a newer version of an image than the one it baked.
public enum ImageUpdateMode: String, Sendable, CaseIterable, Equatable {
    /// Never check this image.
    case off
    /// Check, and raise a warning alert when a newer version exists. Changes nothing.
    case notify
    /// Check, and queue the rebuild as a fix that waits for `kinhin heal approve`.
    case approve
    /// Check, and rebuild on its own once the queue has been quiet for `quiet_minutes`.
    case auto
}

extension KinhinConfig {
    /// Image updates (`image_updates:`): how often kinhin asks the registry whether a prepared image has a newer
    /// version, and what it does about one. An image whose `base_image:` is pinned to a digest is never touched,
    /// because the pin says to stay put. `notify` is the default, and the check is one anonymous registry request
    /// per image per interval.
    public struct ImageUpdatesConfig: Sendable, Equatable {
        /// The mode for every image that has no `update:` of its own.
        public var mode: ImageUpdateMode
        /// Hours between registry checks.
        public var checkIntervalHours: Int
        /// `auto` only: minutes with nothing queued and no VM busy before a rebuild may start.
        public var quietMinutes: Int

        public static let checkIntervalHoursRange = 1...168
        public static let quietMinutesRange = 1...1440

        public init(mode: ImageUpdateMode = .notify, checkIntervalHours: Int = 24, quietMinutes: Int = 10) {
            self.mode = mode
            self.checkIntervalHours = checkIntervalHours
            self.quietMinutes = quietMinutes
        }

        public static let `default` = ImageUpdatesConfig()

        /// The mode that applies to the image with this `update:` override (nil inherits `mode`).
        public func effectiveMode(override: ImageUpdateMode?) -> ImageUpdateMode { override ?? mode }
    }
}
