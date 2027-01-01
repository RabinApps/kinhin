import Foundation

extension KinhinConfig {
    /// `job_resources:`: jobs may ask for the CPUs and memory of their VM or container with `runs-on:` labels (see
    /// `JobResources`). Off by default, and then nothing about routing, labels or scaling changes.
    public struct JobResourcesConfig: Sendable, Equatable {
        public var enabled: Bool
        /// The most one job may ask for; nil = what its runtime may use.
        public var maxCPUs: Int?
        public var maxMemoryGB: Int?

        public init(enabled: Bool = false, maxCPUs: Int? = nil, maxMemoryGB: Int? = nil) {
            self.enabled = enabled
            self.maxCPUs = maxCPUs
            self.maxMemoryGB = maxMemoryGB
        }

        public static let off = JobResourcesConfig()
    }
}
