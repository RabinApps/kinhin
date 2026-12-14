import Foundation

extension DoctorReport {
    /// What the tier B sandbox needs (`SandboxRequirements`), present when the config has sandboxed tasks or host
    /// routes.
    public struct SandboxSection: Codable, Equatable, Sendable {
        /// Every requirement is met.
        public let ok: Bool
        /// A task runs in the sandbox, so it cannot start while `ok` is false (and the report is not `ready`).
        public let required: Bool
        public let checks: [SandboxRequirements.Check]
        /// The command that installs what is missing, null when nothing is.
        public let fix: String?
        /// For host routes still in the warn-only release: what the sandbox would block. Empty otherwise.
        public let hostWouldBlock: [String]
    }
}
