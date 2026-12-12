/// Where `DefaultTaskExecutor` would run a task, for UIs that must not claim more isolation than a run gets.
public enum TaskRunMode: String, Sendable, Equatable, CaseIterable {
    /// Under the `srt` sandbox on this Mac.
    /// Which account it runs as is `TaskDefinition.sandboxAccount`.
    case sandboxed
    /// In a fresh Tart VM or Apple container, deleted afterwards.
    case virtualMachine
    /// Directly on this Mac as your user (`isolation: none`).
    case unisolated
    /// The task asks for something no executor provides (`runtime: docker`): the run is refused.
    case unavailable
}

extension TaskDefinition {
    public var runMode: TaskRunMode {
        if isolation == .none { return .unisolated }
        if runsSandboxed { return .sandboxed }
        switch runtime {
        case nil, .tart, .container: return .virtualMachine
        case .docker, .sandboxed: return .unavailable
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
    public var sandboxAccount: TaskSandboxAccount? {
        guard runMode == .sandboxed else { return nil }
        return isolation == .strict ? .separate : .yours
    }

    /// Where the task runs, in the words of the docs and the CLI.
    public var runsIn: String {
        switch runMode {
        case .sandboxed: return sandboxAccount == .separate ? "sandbox user" : "sandbox"
        case .virtualMachine: return runtime == .container ? "container" : "VM"
        case .unisolated: return "this Mac, unisolated"
        case .unavailable: return "cannot run"
        }
    }
}
