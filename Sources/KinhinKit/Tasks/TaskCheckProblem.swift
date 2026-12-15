import Foundation

/// Why a task cannot be checked here. The English description is for the CLI; the app localizes it.
public enum TaskCheckProblem: Codable, Equatable, Sendable {
    /// The task asks for `runtime: docker`, which tasks cannot run in.
    case dockerRuntime

    public var englishDescription: String {
        switch self {
        case .dockerRuntime:
            return "it asks for runtime docker, and tasks do not run in Docker. Use tart, container or sandboxed"
        }
    }
}
