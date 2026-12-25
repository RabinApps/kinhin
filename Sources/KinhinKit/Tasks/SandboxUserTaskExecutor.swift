import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// Runs a task under `srt` as one of the sandbox users (`kinhin sandbox install`): `isolation: strict` with
/// `runtime: sandboxed`. The user cannot read the installing user's processes, environment or home, which Seatbelt
/// alone cannot prevent between processes of one user.
///
/// The user is treated like a guest: the script, variables and secrets reach it on stdin of `sudo`, nothing of this
/// process's environment goes along, and artifacts come back through a script. One run holds one user; its processes
/// are ended and its files removed before and after.
public struct SandboxUserTaskExecutor: TaskExecutor {
    /// What the executor reaches outside itself; tests replace each with a fake.
    struct Environment: Sendable {
        var shell: any ShellRunning
        var system: any SandboxUserSystem
        var layout: SandboxUserLayout
        var currentUID: UInt32
        var ownerHost: SandboxHost
        var requirements: SandboxRequirements
        var tools: SandboxUserTools
        var callerEnvironment: [String: String]
        var pollInterval: Duration

        static func live(shell: any ShellRunning) -> Environment {
            Environment(
                shell: shell, system: LiveSandboxUserSystem(), layout: .standard, currentUID: getuid(),
                ownerHost: .current(),
                requirements: SandboxRequirements(shell: shell, locate: SandboxUserTools.locate),
                tools: .live, callerEnvironment: ProcessInfo.processInfo.environment, pollInterval: .seconds(2))
        }
    }

    static let cleanTimeout: TimeInterval = 300

    let environment: Environment

    public init(shell: any ShellRunning = Shell.processGroup) {
        self.init(environment: .live(shell: shell))
    }

    init(environment: Environment) {
        self.environment = environment
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        let task = request.task
        var accounts: [SandboxUserAccount]
        let tools: SandboxRequirements.Tools
        do {
            if let limit = SandboxLimit.required(by: task.run) { throw SandboxError.unavailable(limit) }
            accounts = try installedAccounts()
            tools = try await environment.tools.resolveTools(environment.requirements, accounts: accounts)
        } catch let error as SandboxError {
            // A refusal: retrying cannot change it.
            throw TaskError.sandbox(TaskSandboxProblem(error))
        }
        let (slot, darwinTemp) = try await cleanSlot(from: &accounts, timeout: task.timeout)
        let account = slot.account
        do {
            // Cleaning is not cancelled half way; a run cancelled meanwhile does not start.
            try Task.checkCancellation()
            let script = try script(for: request, account: account, tools: tools, darwinTemp: darwinTemp)
            return start(script: script, slot: slot)
        } catch {
            await finish(slot)
            if let error = error as? SandboxError { throw TaskError.sandbox(TaskSandboxProblem(error)) }
            throw error
        }
    }

    /// A free user with nothing left in it. One that cannot be cleaned stays marked for the sweep and the next free one
    /// is tried, so it does not stop the whole pool.
    private func cleanSlot(from accounts: inout [SandboxUserAccount], timeout: TimeInterval) async throws -> (
        SandboxUserSlot, darwinTemp: String?
    ) {
        while true {
            let slot: SandboxUserSlot
            do {
                slot = try await acquire(accounts, timeout: timeout)
            } catch let error as SandboxError {
                throw TaskError.sandbox(TaskSandboxProblem(error))
            }
            do {
                try slot.mark(dirty: true)
                // Whatever an earlier run left, however it ended, goes before this one sees it.
                return (slot, try await clean(slot.account))
            } catch let error as TaskError {
                accounts.removeAll { $0 == slot.account }
                guard !accounts.isEmpty else {
                    await finish(slot)
                    throw error
                }
                Log.warn("sandbox", error.localizedDescription)
            } catch let error as SandboxError {
                accounts.removeAll { $0 == slot.account }
                guard !accounts.isEmpty else {
                    await finish(slot)
                    throw TaskError.sandbox(TaskSandboxProblem(error))
                }
                Log.warn("sandbox", error.localizedDescription)
            }
        }
    }

    /// The pool's accounts. Refuses when there is none, naming the command that installs it.
    func installedAccounts() throws -> [SandboxUserAccount] {
        let manifest = try SandboxUserManifest.load(environment.layout, system: environment.system)
        guard let manifest else {
            throw TaskError.sandbox(.usersNotInstalled(installCommand: SandboxUserStatus.installCommand))
        }
        guard manifest.ownerUID == environment.currentUID else {
            throw TaskError.sandbox(.usersWrongOwner(owner: manifest.owner))
        }
        // Without these a run could not give up `launchd`, or could not name its own user afterwards.
        guard SandboxUserInstaller.detachProblems(manifest, environment.layout, system: environment.system).isEmpty
        else {
            throw TaskError.sandbox(.usersNeedReinstall(installCommand: SandboxUserStatus.installCommand))
        }
        let accounts = manifest.accounts(in: environment.layout)
        // The scripts end every process and remove every file of the user they run as.
        guard !accounts.contains(where: { $0.uid == environment.currentUID }) else {
            throw TaskError.sandbox(.usersUseYourID)
        }
        return accounts
    }

    private func acquire(_ accounts: [SandboxUserAccount], timeout: TimeInterval) async throws -> SandboxUserSlot {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            try Task.checkCancellation()
            if let slot = try SandboxUserSlot.take(from: accounts) { return slot }
            guard Date() < deadline else {
                throw TaskSlotError.timedOut("all \(accounts.count) sandbox users are running a task")
            }
            try await Task.sleep(for: environment.pollInterval)
        }
    }

    func script(
        for request: TaskExecutionRequest, account: SandboxUserAccount, tools: SandboxRequirements.Tools,
        darwinTemp: String?
    ) throws -> String {
        let task = request.task
        let owner = environment.ownerHost
        let directory = SandboxTaskDirectory(
            root: URL(fileURLWithPath: SandboxUserScripts.runDirectory(account), isDirectory: true))
        // The paths are the sandbox user's own; the person's home and kinhin's files are denied by name as well.
        let host = SandboxHost(
            home: account.home, darwinTemp: darwinTemp ?? "", darwinCache: "",
            supportDirectory: owner.supportDirectory, detached: true)
        let launcher = SrtLauncher(
            requirements: environment.requirements, host: host, callerEnvironment: environment.callerEnvironment)
        // `~` is the person's home, and the refusals are about their keys.
        let allowRead = task.allowRead.map { SandboxReadRules.expanded($0, home: owner.home) }.filter {
            SandboxReadRules.refusal(of: $0, home: owner.home, supportDirectory: owner.supportDirectory) == nil
        }
        var variables = request.environment
        variables["KINHIN_TASK"] = task.name
        variables["KINHIN_TASK_RUN_ID"] = request.runID
        variables["KINHIN_TASK_ATTEMPT"] = String(request.attempt)
        let plan = try launcher.plan(
            script: task.run, environment: variables, profile: task.profile, directory: directory, tools: tools,
            allowedDomains: task.network,
            isolatedFrom: [environment.layout.root, owner.home, owner.supportDirectory],
            hasSecrets: !request.secrets.isEmpty, allowRead: allowRead, inspectTLS: task.inspectTLS)
        return SandboxUserScripts.run(
            account, plan: plan, directory: directory, secrets: request.secrets, allowRead: allowRead,
            helper: environment.layout.helper)
    }

    private func start(script: String, slot: SandboxUserSlot) -> any TaskExecution {
        let output = TaskOutputQueue()
        let executor = self
        let account = slot.account
        let process = launch(argv: SandboxSudoers.argv(account), script: script, output: output) {
            await executor.endProcesses(account)
        }
        return SandboxUserTaskExecution(
            output: output.stream, process: process, executor: self, slot: Locked(slot))
    }

    /// Runs `script` as the user `argv` names, with its output into `output`. `afterRun` runs once the process has
    /// ended, before anything is collected from the user's files.
    func launch(
        argv: [String], script: String, output: TaskOutputQueue, afterRun: @escaping @Sendable () async -> Void
    ) -> Task<Int32, Error> {
        let shell = environment.shell
        return Task<Int32, Error> {
            defer { output.finish() }
            let blocked = Locked<String?>(nil)
            do {
                // No timeout of its own: the runner enforces the task's timeout and cancels.
                let result = try await Shell.$retainedOutputBytes.withValue(TaskOutputQueue.retainedBytes) {
                    try await shell.run(
                        argv, input: Data(script.utf8),
                        cwd: URL(fileURLWithPath: "/"), timeout: TimeInterval(Int32.max),
                        onStdout: { chunk in
                            if let line = SandboxLimit.explanation(forOutput: chunk) {
                                blocked.withLock { $0 = line }
                            }
                            output.append(chunk)
                        })
                }
                // Before the caller collects artifacts: nothing of the run may still be changing them.
                await afterRun()
                if result.exitCode != 0 {
                    // The script's stderr is in stdout; what is left here is `sudo` or `srt` failing to start it.
                    if !result.stderr.isEmpty { output.appendLast(result.stderr) }
                    if let line = blocked.withLock({ $0 }) { output.appendLast("\(line)\n") }
                }
                return result.exitCode
            } catch {
                await afterRun()
                throw error
            }
        }
    }

    // MARK: - Scripts run as the user

    private func runAs(
        _ account: SandboxUserAccount, _ script: String, timeout: TimeInterval, argv: [String]? = nil
    ) async throws -> ShellResult {
        try await environment.shell.run(
            argv ?? SandboxSudoers.argv(account), input: Data(script.utf8), cwd: URL(fileURLWithPath: "/"),
            timeout: timeout)
    }

    /// Ends the user's processes. Detached, so a cancelled caller does not skip it.
    func endProcesses(_ account: SandboxUserAccount) async {
        let executor = self
        await Task.detached {
            await bestEffortAsync("sandbox", "ending the processes of \(account.name)") {
                _ = try await executor.runAs(
                    account, SandboxUserScripts.endProcesses(account), timeout: Self.cleanTimeout)
            }
        }.value
    }

    /// Ends the user's processes and removes its files; returns its Darwin temp directory. Throws when anything is
    /// left, so a user is never handed to a run with an earlier one's remains.
    func clean(_ account: SandboxUserAccount) async throws -> String? {
        let executor = self
        await endProcesses(account)
        let result = try await Task.detached {
            try await executor.runAs(account, SandboxUserScripts.clean(account), timeout: Self.cleanTimeout)
        }.value
        guard result.succeeded else {
            throw TaskError.sandbox(.couldNotClean(user: account.name, detail: result.failureExcerpt))
        }
        return SandboxUserScripts.darwinTemp(in: result.stdout)
    }

    /// Cleans the user and records that it is clean; a user that could not be cleaned stays marked for a sweep.
    func finish(_ slot: SandboxUserSlot) async {
        await bestEffortAsync("sandbox", "cleaning \(slot.account.name)") {
            _ = try await clean(slot.account)
            try slot.mark(dirty: false)
        }
    }

    /// Cleans the users a dead process left behind. Runs `sudo` only for a user its lock file marks as used and that
    /// nobody holds.
    public func sweepLeftovers() async {
        let accounts: [SandboxUserAccount]
        do {
            accounts = try installedAccounts()
        } catch {
            return  // Not installed, or not for this user: nothing of ours to clean.
        }
        for account in accounts where SandboxUserSlot.isDirty(account) {
            do {
                if let slot = try SandboxUserSlot.take(from: [account]) { await finish(slot) }
            } catch {
                Log.warn("sandbox", "sweeping \(account.name) failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Artifacts

    /// Copies artifacts out of the user's work folder. `argv` runs the collecting script as the user; by default the
    /// pooled user's (`SandboxSudoers.argv`).
    func collect(
        _ account: SandboxUserAccount, matching patterns: [String], into destination: URL, argv: [String]? = nil
    ) async throws -> [String] {
        let prefix = SandboxUserScripts.guardLines(account).joined(separator: "\n") + "\n"
        return try await VMTaskExecution.collect(
            matching: patterns, into: destination,
            directory: SandboxUserScripts.quoted(SandboxUserScripts.workDirectory(account))
        ) { script, limit in
            let result = try await Shell.$outputLimit.withValue(limit) {
                try await runAs(account, "{\n\(prefix)\(script)\n} </dev/null\n", timeout: 600, argv: argv)
            }
            guard result.succeeded else {
                throw TaskError.runtime(.sandboxUserArtifactsUnreadable(detail: result.failureExcerpt))
            }
            return result.stdout
        }
    }
}

/// One run holding a sandbox user. The user is given back by `destroy()`, and nothing is run as it afterwards: it
/// may be another run's by then.
struct SandboxUserTaskExecution: TaskExecution {
    let output: AsyncStream<String>
    let process: Task<Int32, Error>
    let executor: SandboxUserTaskExecutor
    let slot: Locked<SandboxUserSlot?>

    func wait() async throws -> Int32 {
        try await process.value
    }

    func cancel() async {
        process.cancel()
        // Holding the slot for the length of the call keeps the user this run's.
        guard let held = slot.withLock({ $0 }) else { return }
        await executor.endProcesses(held.account)
    }

    func collectArtifacts(matching patterns: [String], into destination: URL) async throws -> [String] {
        guard let held = slot.withLock({ $0 }) else { return [] }
        return try await executor.collect(held.account, matching: patterns, into: destination)
    }

    func destroy() async {
        process.cancel()
        let held = slot.withLock { slot -> SandboxUserSlot? in
            defer { slot = nil }
            return slot
        }
        guard let held else { return }
        // The run's own `sudo` has ended before its files are removed.
        _ = await process.result
        await executor.finish(held)
    }
}
