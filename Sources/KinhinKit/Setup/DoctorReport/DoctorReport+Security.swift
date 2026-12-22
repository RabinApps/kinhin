import Foundation

extension DoctorReport {
    /// Isolation and transport settings that decide how far a hostile job
    /// can reach: Softnet, plain-http accounts, the shared toolchain cache.
    /// Advisories (`warnings`) alone never make the report not-ready; missing required Softnet and a config entry
    /// `isolation: strict` refuses (named in `warnings`) do.
    public struct SecuritySection: Codable, Equatable, Sendable {
        /// Every runner VM boots behind Softnet (`tart_softnet`, or `strict` for all of them).
        public let softnetEnabled: Bool
        /// Some VM has to boot behind Softnet (`tart_softnet` or `isolation: strict`); nil in older reports.
        public let softnetRequired: Bool?
        /// Whether the `softnet` binary was found.
        public let softnetInstalled: Bool
        /// False when something the config asks for cannot start: Softnet is required but not installed, or
        /// `isolation: strict` refuses a `docker` or `container` entry.
        public let ok: Bool
        /// Repair command for the not-ok state, null otherwise.
        public let fix: String?
        /// Accounts that opted in to a non-loopback `http://` instance.
        public let insecureHTTPAccounts: [String]
        /// A project with `share_cache` runs under `isolation: none`, so its jobs write the shared cache itself. Under
        /// any other mode a job writes only its own private copy of the cache.
        public let sharedCacheWritable: Bool
        /// Human-readable advisories, ready to print.
        public let warnings: [String]
        /// Why the guest's SSH host key could not be pinned on the last VM boot
        /// (connections then skip host key verification); null when pinning works.
        public let hostKeyUnpinned: String?
        /// The `isolation:` posture; null in reports from before it existed.
        public let isolation: IsolationPosture?

        public init(
            softnetEnabled: Bool, softnetInstalled: Bool, ok: Bool, fix: String?, insecureHTTPAccounts: [String],
            sharedCacheWritable: Bool, warnings: [String], hostKeyUnpinned: String? = nil,
            isolation: IsolationPosture? = nil, softnetRequired: Bool? = nil
        ) {
            self.isolation = isolation
            self.hostKeyUnpinned = hostKeyUnpinned
            self.softnetEnabled = softnetEnabled
            self.softnetRequired = softnetRequired
            self.softnetInstalled = softnetInstalled
            self.ok = ok
            self.fix = fix
            self.insecureHTTPAccounts = insecureHTTPAccounts
            self.sharedCacheWritable = sharedCacheWritable
            self.warnings = warnings
        }
    }
}
