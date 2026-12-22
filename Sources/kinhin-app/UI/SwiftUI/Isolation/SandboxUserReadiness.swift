import KinhinKit

/// Whether `isolation: strict` tasks with `runtime: sandboxed` can run, as far as the app can tell without `sudo`,
/// which it never runs.
struct SandboxUserReadiness: Equatable, Sendable {
    enum State: Equatable {
        case ready, notInstalled, needsAttention
    }

    var status: SandboxUserStatus
    /// `SandboxUserStatus.toolProblems()`: the programs a sandbox user could not run.
    var toolProblems: [String] = []

    static func probe() async throws -> SandboxUserReadiness {
        SandboxUserReadiness(
            status: try await SandboxUserStatus.probe(checkingSudo: false),
            toolProblems: SandboxUserStatus.toolProblems())
    }

    var state: State {
        if !status.installed, status.fix != nil { return .notInstalled }
        return status.ok ? .ready : .needsAttention
    }

    /// What stands in the way. An installed pool's status already names the tools it cannot use.
    var problems: [String] { status.installed ? status.problems : status.problems + toolProblems }
}
