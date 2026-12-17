import Foundation

/// Runs a task under `srt` in a private per-run directory (`SandboxTaskDirectory`), destroyed afterwards. The task
/// gets the profile's permissions plus the domains in its `network:` list, an environment holding only the
/// allow-listed variables and its own, and no view of other runs' directories.
public struct SandboxTaskExecutor: TaskExecutor {
    let shell: any ShellRunning
    let launcher: SrtLauncher
    let workRoot: URL

    public init(
        shell: any ShellRunning = Shell.processGroup, launcher: SrtLauncher? = nil,
        workRoot: URL = HostTaskExecutor.defaultWorkRoot
    ) {
        self.shell = shell
        self.launcher = launcher ?? SrtLauncher(requirements: SandboxRequirements(shell: shell))
        self.workRoot = workRoot
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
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
                secrets: request.secrets, allowRead: request.task.allowRead)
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
        let process = Task<Int32, Error> {
            defer { output.finish() }
            // Before the caller collects artifacts, however the run ended.
            defer { reaper.reap() }
            let blocked = Locked<String?>(nil)
            // No timeout of its own: the runner enforces the task's timeout and cancels.
            let result = try await Shell.$retainedOutputBytes.withValue(TaskOutputQueue.retainedBytes) {
                try await shell.run(
                    launch.argv, input: Data(), cwd: work, timeout: TimeInterval(Int32.max),
                    onStdout: { chunk in
                        if let line = SandboxLimit.explanation(forOutput: chunk) { blocked.withLock { $0 = line } }
                        output.append(chunk)
                    })
            }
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
