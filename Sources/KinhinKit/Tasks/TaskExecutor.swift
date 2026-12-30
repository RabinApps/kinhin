import Foundation

/// What an executor is asked to run: one attempt of one task.
public struct TaskExecutionRequest: Sendable, Equatable {
    public var task: TaskDefinition
    public var runID: String
    /// 1-based.
    public var attempt: Int
    /// The task's `env`, plus the secrets that asked for `env: true` (exported as the variable they are named after).
    /// An executor hands these to the process as environment (or stdin), never as command-line arguments, which `ps`
    /// lists.
    public var environment: [String: String]
    /// The task's resolved `secrets`, by name. An executor puts each in an owner-only file (`TaskSecretFiles`) and
    /// removes the files after the run. A secret not in `environment` above never enters a variable or a command line.
    public var secrets: [String: String]

    public init(
        task: TaskDefinition, runID: String, attempt: Int, environment: [String: String],
        secrets: [String: String] = [:]
    ) {
        self.task = task
        self.runID = runID
        self.attempt = attempt
        self.environment = environment
        self.secrets = secrets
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
    /// Throws when something is left behind (a user that could not be removed): the run then fails, and the
    /// instance is not reused.
    func destroy() async throws
}

/// Looks up the value of a `secrets:` Keychain item.
public protocol TaskSecretResolving: Sendable {
    func secret(item: String) throws -> String?
}

/// Picks where a task runs from what it asks for:
///
/// | `isolation` | `runtime` | runs |
/// |---|---|---|
/// | `none` | | on this Mac (`HostTaskExecutor`) |
/// | `shared` | unset or `sandboxed` | under `srt` (`SandboxTaskExecutor`) |
/// | `strict` | `sandboxed` | under `srt` as a macOS user made for the run (`EphemeralUserTaskExecutor`) |
/// | `strict` | unset or `tart` | in a fresh Tart VM (`VMTaskExecutor`) |
/// | `strict` | `container` | in a fresh Apple container (`VMTaskExecutor`) |
/// | `shared` | `tart` or `container` | the same: a fresh instance per run |
/// | `shared` | `docker` | in a fresh, hardened Docker container (`VMTaskExecutor`) |
/// | `strict` | `docker` | the same on a Linux host; refused on a Mac |
///
/// The sandbox user is a macOS account, so a Linux host refuses `strict` with `sandboxed`.
///
/// On a Mac every Docker container shares one VM, so `strict` with `runtime: docker` throws
/// `TaskError.isolationUnavailable`: the task is not run, rather than run with less protection than it asked for.
public struct DefaultTaskExecutor: TaskExecutor {
    private let host: any TaskExecutor
    private let sandbox: any TaskExecutor
    private let sandboxUser: any TaskExecutor
    private let virtualMachine: any TaskExecutor
    private let workRoot: URL?
    private let isMacOSHost: Bool

    /// `processShell` runs the tasks that execute on this Mac (host and sandbox).
    public init(
        shell: any ShellRunning = Shell(), processShell: any ShellRunning = Shell.processGroup,
        workRoot: URL = HostTaskExecutor.defaultWorkRoot
    ) {
        self.init(
            host: HostTaskExecutor(shell: processShell, workRoot: workRoot),
            sandbox: SandboxTaskExecutor(
                shell: processShell, workRoot: workRoot, launchd: Self.launchdKeeper,
                ownUser: HostPlatform.hasMacRuntimes ? .system : nil),
            sandboxUser: Self.strictSandboxUsers(shell: processShell),
            virtualMachine: VMTaskExecutor(shell: shell), workRoot: workRoot)
    }

    /// The `strict` sandbox user: a user made for each run (`EphemeralUserTaskExecutor`), or the older pool when
    /// `KINHIN_SANDBOX_POOLED_USERS=1` says so.
    static func strictSandboxUsers(shell: any ShellRunning) -> any TaskExecutor {
        if ProcessInfo.processInfo.environment["KINHIN_SANDBOX_POOLED_USERS"] == "1" {
            return SandboxUserTaskExecutor(shell: shell)
        }
        return EphemeralUserTaskExecutor(shell: shell)
    }

    /// Only macOS has a login session to put back.
    private static var launchdKeeper: SandboxLaunchdKeeper? {
        #if canImport(Darwin)
            SandboxLaunchdKeeper()
        #else
            nil
        #endif
    }

    init(
        host: any TaskExecutor, sandbox: any TaskExecutor, sandboxUser: any TaskExecutor,
        virtualMachine: any TaskExecutor, workRoot: URL? = nil, isMacOSHost: Bool = HostPlatform.hasMacRuntimes
    ) {
        self.isMacOSHost = isMacOSHost
        self.sandboxUser = sandboxUser
        self.host = host
        self.sandbox = sandbox
        self.virtualMachine = virtualMachine
        self.workRoot = workRoot
    }

    /// Removes what runs of dead processes left behind: task VMs and containers, secret files, and the processes and
    /// files of a sandbox user.
    public func sweepLeftovers() async {
        if let workRoot { TaskSecretFiles.sweep(workRoot) }
        await (virtualMachine as? VMTaskExecutor)?.sweepLeftovers()
        // The pool may hold what an earlier version's run left, also when runs now get a user of their own.
        let pool = (sandboxUser as? EphemeralUserTaskExecutor)?.pool ?? sandboxUser as? SandboxUserTaskExecutor
        await pool?.sweepLeftovers()
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        if let workRoot { TaskSecretFiles.sweep(workRoot) }
        let task = request.task
        if task.isolation == .none { return try await host.start(request) }
        if task.runsSandboxed {
            guard task.isolation == .strict else { return try await sandbox.start(request) }
            guard isMacOSHost else { throw TaskError.sandbox(.usersNeedMac) }
            return try await sandboxUser.start(request)
        }
        switch task.runtime {
        case nil, .tart, .container:
            guard isMacOSHost else { throw TaskError.isolationUnavailable(task.isolation, isMacOSHost: false) }
            return try await virtualMachine.start(request)
        case .docker where task.runMode(isMacOSHost: isMacOSHost) == .dockerContainer:
            return try await virtualMachine.start(request)
        case .docker, .sandboxed: throw TaskError.isolationUnavailable(task.isolation, isMacOSHost: isMacOSHost)
        }
    }
}
