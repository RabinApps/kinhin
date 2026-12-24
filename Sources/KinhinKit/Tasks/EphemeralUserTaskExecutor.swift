import Foundation

/// Runs a task under `srt` as a macOS user made for that one run and removed after it (`isolation: strict` with
/// `runtime: sandboxed`, the default). The run's temp, cache and SwiftPM state are the user's own, so no other run
/// can see or write them, and nothing a run leaves behind is handed to the next one.
///
/// The root helper makes and removes the user (`EphemeralUserProvisioner`); everything else (the script, the secrets
/// on stdin, the artifacts) is the pooled executor's, which this one reuses. A user that cannot be removed fails the
/// run: it is never reused, and `kinhin doctor` reports what is left (`EphemeralUserStatus`).
///
/// `KINHIN_SANDBOX_POOLED_USERS=1` selects the older pool of users (`SandboxUserTaskExecutor`) instead.
public struct EphemeralUserTaskExecutor: TaskExecutor {
    /// The pooled executor, for the checks, the script and the process; it never takes one of the pool's users here.
    let pool: SandboxUserTaskExecutor
    let provisioner: EphemeralUserProvisioner

    public init(shell: any ShellRunning = Shell.processGroup) {
        self.init(pool: SandboxUserTaskExecutor(shell: shell), provisioner: EphemeralUserProvisioner(shell: shell))
    }

    init(pool: SandboxUserTaskExecutor, provisioner: EphemeralUserProvisioner) {
        self.pool = pool
        self.provisioner = provisioner
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        let task = request.task
        let tools: SandboxRequirements.Tools
        do {
            if let limit = SandboxLimit.required(by: task.run) { throw SandboxError.unavailable(limit) }
            let accounts = try pool.installedAccounts()
            tools = try await pool.environment.tools.resolveTools(pool.environment.requirements, accounts: accounts)
        } catch let error as SandboxError {
            // A refusal: retrying cannot change it.
            throw TaskError.sandbox(TaskSandboxProblem(error))
        }
        let user: EphemeralUser
        do {
            user = try await provisioner.create()
        } catch let error as SandboxError {
            throw TaskError.sandbox(TaskSandboxProblem(error))
        }
        do {
            // Cancelled while the user was being made: nothing runs, and the user is taken back.
            try Task.checkCancellation()
            let script = try pool.script(for: request, account: user.account, tools: tools, darwinTemp: nil)
            return start(script: script, user: user)
        } catch {
            await removeAfterFailedStart(user)
            if let error = error as? SandboxError { throw TaskError.sandbox(TaskSandboxProblem(error)) }
            throw error
        }
    }

    private func start(script: String, user: EphemeralUser) -> any TaskExecution {
        let output = TaskOutputQueue()
        // Nothing to end here: the user's processes end when the user is removed, in `destroy`.
        let process = pool.launch(argv: provisioner.runArguments(user), script: script, output: output) {}
        return EphemeralUserTaskExecution(
            output: output.stream, process: process, pool: pool, provisioner: provisioner, user: Locked(user))
    }

    /// A run that never started takes its user back. A user that cannot be removed is reported in the log, and
    /// `kinhin doctor` lists it.
    private func removeAfterFailedStart(_ user: EphemeralUser) async {
        do {
            try await provisioner.remove(user)
        } catch {
            Log.warn(
                "sandbox", "could not remove \(user.name) after a run that did not start: \(error.localizedDescription)"
            )
        }
    }
}

/// One run holding an ephemeral user. `destroy()` removes the user; nothing is run as it afterwards.
struct EphemeralUserTaskExecution: TaskExecution {
    let output: AsyncStream<String>
    let process: Task<Int32, Error>
    let pool: SandboxUserTaskExecutor
    let provisioner: EphemeralUserProvisioner
    let user: Locked<EphemeralUser?>

    func wait() async throws -> Int32 {
        try await process.value
    }

    /// Stops the run's own process. The user's other processes end with the user, in `destroy`.
    func cancel() async {
        process.cancel()
    }

    func collectArtifacts(matching patterns: [String], into destination: URL) async throws -> [String] {
        guard let held = user.withLock({ $0 }) else { return [] }
        return try await pool.collect(
            held.account, matching: patterns, into: destination, argv: provisioner.runArguments(held))
    }

    /// Removes the user, its processes and its home. Throws when that is not complete: the run fails.
    func destroy() async throws {
        process.cancel()
        let held = user.withLock { user -> EphemeralUser? in
            defer { user = nil }
            return user
        }
        guard let held else { return }
        // The run's own `sudo` has ended before the user is removed under it.
        _ = await process.result
        do {
            try await provisioner.remove(held)
        } catch {
            throw TaskError.sandbox(.couldNotClean(user: held.name, detail: error.localizedDescription))
        }
    }
}
