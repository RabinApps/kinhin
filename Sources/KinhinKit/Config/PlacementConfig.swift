import Foundation

extension KinhinConfig {
    /// `placement:`: general `runs-on:` names that any container or VM with room may serve (see `Placement`).
    /// Off by default, and then nothing about routing, labels or scaling changes.
    public struct PlacementConfig: Sendable, Equatable {
        /// A named size: the least a target must be configured with to serve `kinhin-<name>`.
        public struct Size: Sendable, Equatable {
            public var cpus: Int
            public var memoryGB: Int
            /// Least disk; nil = no disk requirement.
            public var diskGB: Int?

            public init(cpus: Int = 0, memoryGB: Int = 0, diskGB: Int? = nil) {
                self.cpus = cpus
                self.memoryGB = memoryGB
                self.diskGB = diskGB
            }
        }

        public var enabled: Bool
        public var sizes: [String: Size]
        /// Targets kept out of general names: a `container.pools:` or `images:` name, `tart`, `container` or `docker`.
        public var exclude: [String]

        public init(enabled: Bool = false, sizes: [String: Size] = [:], exclude: [String] = []) {
            self.enabled = enabled
            self.sizes = sizes
            self.exclude = exclude
        }

        public static let off = PlacementConfig()
    }
}
