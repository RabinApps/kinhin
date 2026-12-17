/// Where `DefaultTaskExecutor` would run a task, for UIs that must not claim more isolation than a run gets.
public enum TaskRunMode: String, Sendable, Equatable, CaseIterable {
    /// Under the `srt` sandbox on this host: Seatbelt on a Mac, bubblewrap on Linux.
    /// Which account it runs as is `TaskDefinition.sandboxAccount`.
    case sandboxed
    /// In a fresh Tart VM or Apple container, deleted afterwards.
    case virtualMachine
    /// In a fresh, hardened Docker container, deleted afterwards. Not `virtualMachine`: it shares its kernel with every
    /// other container, and on a Linux host with the host itself.
    case dockerContainer
    /// Directly on this Mac as your user (`isolation: none`).
    case unisolated
    /// The task asks for something no executor provides here (`isolation: strict` with `runtime: docker` on a Mac or
    /// `runtime: sandboxed` on Linux, and every VM or Apple container on Linux): the run is refused.
    case unavailable
}

extension TaskDefinition {
    public var runMode: TaskRunMode { runMode(isMacOSHost: HostPlatform.hasMacRuntimes) }

    /// `strict` refuses Docker on a Mac, where all containers share one VM, as it does for runners
    /// (`StrictRefusal.docker`).
    func runMode(isMacOSHost: Bool) -> TaskRunMode {
        if isolation == .none { return .unisolated }
        if runsSandboxed { return isolation == .strict && !isMacOSHost ? .unavailable : .sandboxed }
        switch runtime {
        case nil, .tart, .container: return isMacOSHost ? .virtualMachine : .unavailable
        case .docker:
            return isolation == .strict && StrictRefusal.docker(isMacOSHost: isMacOSHost) != nil
                ? .unavailable : .dockerContainer
        case .sandboxed: return .unavailable
        }
    }
}

/// The macOS account a sandboxed run uses. `TaskRunMode.sandboxed` covers both.
public enum TaskSandboxAccount: String, Codable, Sendable, CaseIterable {
    /// Your own (`isolation: shared`): the task can read your other processes' environment and arguments.
    case yours
    /// A sandbox user of `kinhin sandbox install` (`isolation: strict` with `runtime: sandboxed`).
    case separate
}

extension TaskDefinition {
    /// Nil when the task does not run in the sandbox.
    public var sandboxAccount: TaskSandboxAccount? { sandboxAccount(isMacOSHost: HostPlatform.hasMacRuntimes) }

    func sandboxAccount(isMacOSHost: Bool) -> TaskSandboxAccount? {
        guard runMode(isMacOSHost: isMacOSHost) == .sandboxed else { return nil }
        return isolation == .strict ? .separate : .yours
    }

    /// Where the task runs, in the words of the docs and the CLI.
    public var runsIn: String { runsIn(isMacOSHost: HostPlatform.hasMacRuntimes) }

    func runsIn(isMacOSHost: Bool) -> String {
        switch runMode(isMacOSHost: isMacOSHost) {
        case .sandboxed: return sandboxAccount(isMacOSHost: isMacOSHost) == .separate ? "sandbox user" : "sandbox"
        case .virtualMachine: return runtime == .container ? "container" : "VM"
        case .dockerContainer: return "Docker container"
        case .unisolated: return "this \(HostPlatform.noun(isMacOSHost: isMacOSHost)), unisolated"
        case .unavailable: return "cannot run"
        }
    }
}
