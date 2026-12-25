import Foundation

/// Why a task cannot be checked here. The English description is for the CLI; the app localizes it.
public enum TaskCheckProblem: Codable, Equatable, Sendable {
    /// The task asks for `runtime: docker` under `isolation: strict` on a Mac, which is refused.
    case dockerRuntime

    public var englishDescription: String {
        switch self {
        case .dockerRuntime:
            return
                "on a Mac, isolation strict does not run tasks in Docker. Use runtime tart, container or sandboxed, or "
                + "set isolation: shared"
        }
    }
}
