import Foundation

/// What an executor is asked to run: one attempt of one task.
public struct TaskExecutionRequest: Sendable, Equatable {
    public var task: TaskDefinition
    public var runID: String
    /// 1-based.
    public var attempt: Int
    /// The task's `env` and its resolved `secrets`. An executor hands these to the process as environment (or
    /// stdin), never as command-line arguments, which `ps` lists.
    public var environment: [String: String]

    public init(task: TaskDefinition, runID: String, attempt: Int, environment: [String: String]) {
        self.task = task
        self.runID = runID
        self.attempt = attempt
        self.environment = environment
    }
}

/// The seam between the scheduler and wherever a task runs (a Tart VM, a container, the sandbox, this Mac). The
/// scheduler and runner know nothing else about execution, so they are tested against a fake and the sandbox can land
/// behind this protocol without touching them.
public protocol TaskExecutor: Sendable {
    /// Starts one attempt and returns at once, with the instance running. Throws when it cannot start (and for an
    /// isolation the executor does not provide: it must fail, never fall back to a weaker one).
    func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution
}

/// One running attempt.
public protocol TaskExecution: Sendable {
    /// The task's combined stdout and stderr, as it is written. Finishes when the process ends.
    var output: AsyncStream<String> { get }

    /// Waits for the process and returns its exit code. Throws `CancellationError` after `cancel()`.
    func wait() async throws -> Int32

    /// Stops the process (SIGTERM, then SIGKILL after a grace period). Safe to call twice and after the end.
    func cancel() async

    /// Copies files matching `patterns` (relative to the task's working directory) into `destination` and returns the
    /// paths copied, relative to `destination`. Called after `wait()`, before `destroy()`.
    func collectArtifacts(matching patterns: [String], into destination: URL) async throws -> [String]

    /// Destroys the instance and everything in it. Always called, after success, failure, timeout and cancellation.
    func destroy() async
}

/// Looks up the value of a `secrets:` Keychain item.
public protocol TaskSecretResolving: Sendable {
    func secret(item: String) throws -> String?
}

/// The executor of a build that has no sandbox runtime yet: it runs a task on this Mac only when the task says so
/// (`isolation: none`) and refuses everything else with `TaskError.isolationUnavailable`.
///
/// STUB: `strict` and `shared` isolation, and the `runtime:` / `image:` / `network:` settings, belong to the runtime
/// layer (Tart, containers, `TaskSandbox`) and are not wired here. Until they are, the failure is loud and the task
/// is not run, rather than quietly running with less protection than it asked for.
public struct DefaultTaskExecutor: TaskExecutor {
    private let host: HostTaskExecutor

    public init(shell: any ShellRunning = Shell(), workRoot: URL = HostTaskExecutor.defaultWorkRoot) {
        host = HostTaskExecutor(shell: shell, workRoot: workRoot)
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        guard request.task.isolation == .none else { throw TaskError.isolationUnavailable(request.task.isolation) }
        return try await host.start(request)
    }
}
