/// Where `DefaultTaskExecutor` would run a task, for UIs that must not claim more isolation than a run gets.
public enum TaskRunMode: String, Sendable, Equatable, CaseIterable {
    /// Under the `srt` sandbox on this Mac.
    case sandboxed
    /// Directly on this Mac as your user (`isolation: none`).
    case unisolated
    /// The task asks for something no executor provides yet (a VM or container per run): the run is refused.
    case unavailable
}

extension TaskDefinition {
    public var runMode: TaskRunMode {
        if isolation == .none { return .unisolated }
        return runsSandboxed ? .sandboxed : .unavailable
    }
}
