/// Where `DefaultTaskExecutor` would run a task, for UIs that must not claim more isolation than a run gets.
public enum TaskRunMode: String, Sendable, Equatable, CaseIterable {
    /// Under the `srt` sandbox on this Mac.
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
