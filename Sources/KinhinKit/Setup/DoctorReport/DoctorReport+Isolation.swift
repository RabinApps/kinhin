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
        /// `strict_runners_per_vm` as configured; nil in reports from before it existed.
        public let strictRunnersPerVM: Int?
        /// What applies: 1 when an account's forge cannot share a `strict` guest.
        public let strictRunnersPerVMInForce: Int?
        /// Accounts that hold `strict` guests to one runner whatever `strict_runners_per_vm` says.
        public let strictSharedGuestHeldBy: [String]?

        public init(
            fleetMode: String?, untrustedDefault: String = IsolationMode.strict.rawValue, runnersPerVM: Int,
            sharedGuestsWithoutRunnerUsers: [String], overrides: [String: String], unisolated: [String],
            strictNeedsSoftnet: Bool, runnerSandbox: Bool? = nil, strictRunnersPerVM: Int? = nil,
            strictRunnersPerVMInForce: Int? = nil, strictSharedGuestHeldBy: [String]? = nil
        ) {
            self.strictRunnersPerVM = strictRunnersPerVM
            self.strictRunnersPerVMInForce = strictRunnersPerVMInForce
            self.strictSharedGuestHeldBy = strictSharedGuestHeldBy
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
