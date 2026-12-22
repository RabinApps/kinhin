import Foundation

extension DoctorReport.SecuritySection {
    /// What `isolation:` means for this config (see `IsolationPolicy`).
    public struct IsolationPosture: Codable, Equatable, Sendable {
        /// The fleet-wide `isolation:` (`strict`, `shared`, `none`); null = unset, which the fleet treats as `strict`.
        public let fleetMode: String?
        /// Mode in force when nothing is configured: always `strict`.
        public let untrustedDefault: String
        /// `runners_per_vm` as configured.
        public let runnersPerVM: Int
        /// Accounts whose forge cannot keep runners apart while `runners_per_vm > 1`: runners in one VM can read
        /// each other's credentials. Only possible with `isolation: shared` (or `none`).
        public let sharedGuestsWithoutRunnerUsers: [String]
        /// Projects and routes that choose a mode, as `"project acme/web": "strict"`.
        public let overrides: [String: String]
        /// Scopes running `isolation: none`.
        public let unisolated: [String]
        /// Strict jobs boot behind Softnet, so Softnet must be installed for them to start.
        public let strictNeedsSoftnet: Bool
        /// `runner_sandbox` is on; nil in reports from before it was reported.
        public let runnerSandbox: Bool?
        /// The most runners one instance gets after the isolation rules; nil in reports from before it was reported.
        public let runnersPerVMInForce: Int?
        /// Accounts that hold every instance to one runner under `strict`, whatever `runners_per_vm` says.
        public let runnersPerVMHeldBy: [String]?

        public init(
            fleetMode: String?, untrustedDefault: String = IsolationMode.strict.rawValue, runnersPerVM: Int,
            sharedGuestsWithoutRunnerUsers: [String], overrides: [String: String], unisolated: [String],
            strictNeedsSoftnet: Bool, runnerSandbox: Bool? = nil, runnersPerVMInForce: Int? = nil,
            runnersPerVMHeldBy: [String]? = nil
        ) {
            self.runnersPerVMInForce = runnersPerVMInForce
            self.runnersPerVMHeldBy = runnersPerVMHeldBy
            self.runnerSandbox = runnerSandbox
            self.fleetMode = fleetMode
            self.untrustedDefault = untrustedDefault
            self.runnersPerVM = runnersPerVM
            self.sharedGuestsWithoutRunnerUsers = sharedGuestsWithoutRunnerUsers
            self.overrides = overrides
            self.unisolated = unisolated
            self.strictNeedsSoftnet = strictNeedsSoftnet
        }
    }
}
