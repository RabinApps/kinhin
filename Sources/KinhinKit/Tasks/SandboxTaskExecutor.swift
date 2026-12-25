import Foundation

/// Runs a task under `srt` in a private per-run directory (`SandboxTaskDirectory`), destroyed afterwards. The task
/// gets the profile's permissions plus the domains in its `network:` list, an environment holding only the
/// allow-listed variables and its own, and no view of other runs' directories.
public struct SandboxTaskExecutor: TaskExecutor {
    let shell: any ShellRunning
    let launcher: SrtLauncher
    let workRoot: URL
    /// Puts the login session's `launchd` back after a run that kept its connection to it. Nil leaves it as the run
    /// left it.
    let launchd: SandboxLaunchdKeeper?
    /// Asked before every run on a Mac; a run starts only when it allows runs as the user's own account. Nil asks
    /// nothing: for tests, and for Linux, where the sandbox hides the user's other processes.
    let ownUser: OwnUserSandboxPolicy?

    public init(
        shell: any ShellRunning = Shell.processGroup, launcher: SrtLauncher? = nil,
        workRoot: URL = HostTaskExecutor.defaultWorkRoot, launchd: SandboxLaunchdKeeper? = nil,
        ownUser: OwnUserSandboxPolicy? = nil
    ) {
        self.launchd = launchd
        self.ownUser = ownUser
        self.shell = shell
        self.launcher =
            launcher
            ?? SrtLauncher(requirements: SandboxRequirements(shell: shell), detachHelper: SandboxDetach.helper())
        self.workRoot = workRoot
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        if let ownUser, !ownUser.isAllowed { throw TaskError.sandbox(.ownUserOff) }
        let directory = SandboxTaskDirectory(
            root: workRoot.appendingPathComponent(request.runID, isDirectory: true))
        var environment = request.environment
        environment["KINHIN_TASK"] = request.task.name
        environment["KINHIN_TASK_RUN_ID"] = request.runID
        environment["KINHIN_TASK_ATTEMPT"] = String(request.attempt)
        let launch: SrtLauncher.Launch
        let owner: FileLock
        // What an earlier attempt of this run left is not handed to this one; one that cannot be removed stops it.
        try RunDirectory.remove(directory.root)
        do {
            try Paths.createPrivateDirectory(workRoot)
            try Paths.createPrivateDirectory(directory.root)
            owner = try TaskSecretFiles.own(directory.root)
            launch = try await launcher.prepare(
                script: request.task.run, environment: environment, profile: request.task.profile,
                directory: directory, allowedDomains: request.task.network, isolatedFrom: [workRoot.path],
                secrets: request.secrets, allowRead: request.task.allowRead, inspectTLS: request.task.inspectTLS)
        } catch let error as SandboxError {
            // A refusal: retrying cannot change it.
            directory.remove()
            throw TaskError.sandbox(TaskSandboxProblem(error))
        } catch {
            directory.remove()
            throw error
        }
        let output = TaskOutputQueue()
        let shell = self.shell
        let work = directory.work
        let reaper = SandboxReaper(directory: directory)
        // Only a run that can still ask `launchd` can change it.
        let keeper = launcher.detaches(request.task.profile) ? nil : launchd
        let kept = await keeper?.begin() ?? false
        let process = Task<Int32, Error> {
            defer { output.finish() }
            // Before the caller collects artifacts, however the run ended.
            defer { reaper.reap() }
            let blocked = Locked<String?>(nil)
            // No timeout of its own: the runner enforces the task's timeout and cancels.
            let outcome: Result<ShellResult, Error>
            do {
                outcome = .success(
                    try await Shell.$retainedOutputBytes.withValue(TaskOutputQueue.retainedBytes) {
                        try await shell.run(
                            launch.argv, input: Data(), cwd: work, timeout: TimeInterval(Int32.max),
                            onStdout: { chunk in
                                if let line = SandboxLimit.explanation(forOutput: chunk) {
                                    blocked.withLock { $0 = line }
                                }
                                output.append(chunk)
                            })
                    })
            } catch {
                outcome = .failure(error)
            }
            // However the run ended, a cancelled one included: a task of its own is not cancelled with this one.
            // After the reaper: a process the run left behind could undo it again.
            if let keeper, kept {
                reaper.reap()
                await Task.detached { await keeper.end() }.value
            }
            let result = try outcome.get()
            if result.exitCode != 0 {
                // The script's stderr is in stdout; what is left here is `srt` itself failing to start it.
                if !result.stderr.isEmpty { output.appendLast(result.stderr) }
                if let line = blocked.withLock({ $0 }) { output.appendLast("\(line)\n") }
            }
            return result.exitCode
        }
        return HostTaskExecution(
            output: output.stream, process: process, workDirectory: work, scratch: directory.root, owner: owner,
            reaper: reaper)
    }
}
