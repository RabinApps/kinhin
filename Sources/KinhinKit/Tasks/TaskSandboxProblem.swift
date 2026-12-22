import Foundation

/// Why the sandbox refused or could not start a task. The English description is for the CLI; the app localizes it.
public enum TaskSandboxProblem: Codable, Equatable, Sendable {
    case requirement(detail: String)
    case limitUnavailable(SandboxLimit)
    case relativePath(String)
    case hostRunnersUnsupported(scope: String)
    case separateUser(detail: String)
    case usersNotInstalled(installCommand: String)
    case usersWrongOwner(owner: String)
    case usersNeedReinstall(installCommand: String)
    case usersUseYourID
    /// `strict` with `runtime: sandboxed` on a Linux host.
    case usersNeedMac
    case couldNotClean(user: String, detail: String)
    /// `isolation: shared` with `runtime: sandboxed` on a Mac whose administrator has not allowed it.
    case ownUserOff

    public init(_ error: SandboxError) {
        switch error {
        case .requirement(let detail): self = .requirement(detail: detail)
        case .unavailable(let limit): self = .limitUnavailable(limit)
        case .relativePath(let path): self = .relativePath(path)
        case .hostRunnersUnsupported(let scope): self = .hostRunnersUnsupported(scope: scope)
        case .separateUser(let detail): self = .separateUser(detail: detail)
        case .ownUserOff: self = .ownUserOff
        }
    }

    public var englishDescription: String {
        switch self {
        case .requirement(let detail):
            return "the sandbox is not available, so nothing was run: \(detail). Install it with: "
                + SandboxRequirements.installCommand
        case .limitUnavailable(let limit):
            return "\(limit.summary) is not available in the sandbox, so nothing was run. Use a VM runtime, or set "
                + "isolation: none to run it on this \(HostPlatform.noun) without isolation"
        case .relativePath(let path):
            return "sandbox paths must be absolute, got '\(path)'"
        case .hostRunnersUnsupported(let scope):
            return "\(scope) asks for isolation on the host, but kinhin cannot run a CI runner agent inside the "
                + "sandbox yet; no runner was started. Use a VM or container runtime, or set isolation: none on the "
                + "route (it needs consent: true)"
        case .separateUser(let detail):
            return "sandbox user: \(detail)"
        case .usersNotInstalled(let installCommand):
            return "sandbox user: isolation: strict with runtime: sandboxed runs as a separate macOS user, which is "
                + "not installed, so nothing was run. Install it with: \(installCommand) (or set isolation: "
                + "shared to run in the sandbox as your own user)"
        case .usersWrongOwner(let owner):
            return "sandbox user: the sandbox users are installed for \(owner), not for you"
        case .usersNeedReinstall(let installCommand):
            return "sandbox user: the sandbox users were installed by an older kinhin, or their files were changed, "
                + "so nothing was run. Install again with: \(installCommand)"
        case .usersUseYourID:
            return "sandbox user: a sandbox user has your own user id; nothing was run"
        case .usersNeedMac:
            return "sandbox user: isolation: strict with runtime: sandboxed runs as a separate macOS user, which a "
                + "Linux host does not have, so nothing was run. Use runtime: docker, or set isolation: shared to run "
                + "in the sandbox as your own user"
        case .ownUserOff:
            return "sandboxed tasks that run as your own user are off on this Mac, so nothing was run. Use "
                + "isolation: strict with runtime: sandboxed (a separate sandbox user) or a VM, or allow them with: "
                + OwnUserSandboxPolicy.allowCommand
        case .couldNotClean(let user, let detail):
            return "sandbox user: could not clean \(user) (\(detail)), so it was not used. Check "
                + "`kinhin sandbox status`"
        }
    }

    /// Redacts detail that could echo a secret.
    public func redacted() -> TaskSandboxProblem {
        func clean(_ detail: String) -> String { LogRedactor.redact(detail) }
        switch self {
        case .requirement(let detail): return .requirement(detail: clean(detail))
        case .separateUser(let detail): return .separateUser(detail: clean(detail))
        case .couldNotClean(let user, let detail): return .couldNotClean(user: user, detail: clean(detail))
        default: return self
        }
    }
}
