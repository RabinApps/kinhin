import Foundation

/// The one error type of the Sandbox domain. Every case means the command was not run: nothing here is ever answered
/// by running without the sandbox.
public enum SandboxError: LocalizedError, Equatable {
    /// `node`, `rg`, `srt`, `sandbox-exec` (macOS) or `bwrap` and `socat` (Linux) is missing or the wrong version.
    case requirement(String)
    /// The command needs something the sandbox does not provide.
    case unavailable(SandboxLimit)
    /// A path in a policy is not absolute (`srt`'s `~` expansion is unverified, so only absolute paths are written).
    case relativePath(String)
    /// A host CI route asks for a sandbox, which kinhin cannot put around a runner agent yet.
    case hostRunnersUnsupported(String)
    /// The separate sandbox user cannot be installed, removed or used.
    case separateUser(String)
    /// A run as the user's own account, which this Mac does not allow (`OwnUserSandboxPolicy`).
    case ownUserOff

    public var errorDescription: String? {
        switch self {
        case .requirement(let why):
            return "the sandbox is not available, so nothing was run: \(why). Install it with: "
                + SandboxRequirements.installCommand
        case .unavailable(let limit):
            return "\(limit.summary) is not available in the sandbox, so nothing was run. Use a VM runtime, or set "
                + "isolation: none to run it on this \(HostPlatform.noun) without isolation"
        case .relativePath(let path): return "sandbox paths must be absolute, got '\(path)'"
        case .hostRunnersUnsupported(let scope):
            return "\(scope) asks for isolation on the host, but kinhin cannot run a CI runner agent inside the "
                + "sandbox yet; no runner was started. Use a VM or container runtime, or set isolation: none on the "
                + "route (it needs consent: true)"
        case .separateUser(let why): return "sandbox user: \(why)"
        case .ownUserOff: return TaskSandboxProblem.ownUserOff.englishDescription
        }
    }
}
