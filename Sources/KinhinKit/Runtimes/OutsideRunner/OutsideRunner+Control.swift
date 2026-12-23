import Foundation

// OutsideRunner — creating, starting and ending an instance's helper, from any process: the state is on disk.
extension OutsideRunner {
    /// How `start` gets its helper going; tests replace parts.
    struct Launcher: Sendable {
        /// The `kinhin` that answers `OutsideRunnerCommand`.
        var cli: @Sendable () throws -> URL = { try currentCLI() }
        /// How long Atlassian's runner must live before it counts as started.
        var settle: Duration = .seconds(5)
        /// How long the helper may take until it has the runner started.
        var patience: Duration = .seconds(60)
        /// The system it starts the helper on: on Linux it goes into a unit of its own when it can.
        var host: HostOS = .current
        /// What runs `systemd-run` on Linux.
        var shell: any ShellRunning = Shell()
        /// Whether the user's systemd answers, so that the helper can have a unit of its own (Linux).
        var userSystemd: @Sendable (any ShellRunning) async -> Bool = {
            await OutsideRunner.userSystemdAnswers(shell: $0)
        }

        /// The command-line program that belongs to this process. The app and its command line are both called
        /// `kinhin`, and the app must not be started a second time, so where it lies decides.
        static func currentCLI() throws -> URL {
            try cli(forImage: try Daemon.executableImagePath())
        }

        static func cli(forImage path: String) throws -> URL {
            let image = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
            let folder = image.deletingLastPathComponent()
            let candidate: URL? =
                if folder.lastPathComponent == "MacOS",
                    folder.deletingLastPathComponent().lastPathComponent == "Contents"
                {
                    folder.deletingLastPathComponent().appendingPathComponent("Resources/bin/kinhin")
                } else if ["kinhin", "kinhin-app"].contains(image.lastPathComponent) {
                    folder.appendingPathComponent("kinhin")
                } else {
                    nil
                }
            guard let candidate, FileManager.default.isExecutableFile(atPath: candidate.path) else {
                throw ShellError.launchFailed("no kinhin command line belongs to \(path)")
            }
            return candidate
        }
    }

    static func prepare(_ spec: Spec, in base: URL = base) throws {
        guard GuestHostKeyPins.isSafeInstanceID(spec.id) else {
            throw TartError.outsideRunnerUnavailable(vm: spec.id, reason: "its name is unsafe")
        }
        let directory = directory(for: spec.id, in: base)
        try Paths.createPrivateDirectory(directory)
        let layout = try OutsideRunnerLayout(directory: directory)
        try Paths.writePrivateFile(JSONEncoder().encode(spec), to: layout.spec)
    }

    /// The instances there are. Throws when that cannot be told, so nobody takes a running one for gone.
    static func existingIDs(in base: URL = base) throws -> [String] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: base.path) else { return [] }
        return try manager.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isDirectoryKey])
            .filter { try $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true }
            .map(\.lastPathComponent).filter(GuestHostKeyPins.isSafeInstanceID).sorted()
    }

    static func isRunning(id: String, in base: URL = base) -> Bool {
        // No such instance, no helper.
        guard let layout = try? OutsideRunnerLayout(directory: directory(for: id, in: base)) else { return false }
        guard let state = OutsideRunnerState.read(layout), state.ended != true else { return false }
        return state.helper.isAlive
    }

    /// Returns once Atlassian's runner is up. After a failure nothing of it is left running.
    static func start(
        id: String, runner: String, bundle: String, in base: URL = base, with launcher: Launcher = Launcher()
    ) async throws {
        let layout = try OutsideRunnerLayout(directory: directory(for: id, in: base))
        LogRedactor.registerRegistrationSecret(bundle)
        LogRedactor.registerRegistrationSecret(try OutsideRunnerCredential(bundle: bundle).secret)
        guard GuestHostKeyPins.isSafeInstanceID(runner) else {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: "the runner's name is unsafe")
        }
        guard OutsideRunnerState.read(layout)?.helper.isAlive != true else {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: "its helper runs already")
        }
        for old in [layout.stopped, layout.state, logFile(for: id, runner: runner, in: base)]
        where FileManager.default.fileExists(atPath: old.path) {
            try FileManager.default.removeItem(at: old)
        }
        do {
            try await launch(layout, id: id, input: Data("\(runner)\n\(bundle)\n".utf8), with: launcher)
            try await waitUntilUp(layout, launcher)
        } catch {
            await stop(id: id, in: base, host: launcher.host, shell: launcher.shell)
            if error is CancellationError { throw error }
            throw TartError.outsideRunnerUnavailable(
                vm: id, reason: "\(error.localizedDescription) \(logTail(layout, runner: runner))")
        }
    }

    /// Ends the runner, its scripts and the helper, powers the VM off and deletes the instance's disk. Nothing of the
    /// instance runs or can start a VM afterwards. Its VM and directory are the caller's to delete.
    /// On Linux the helper's unit is stopped too, so nothing of it lingers.
    static func stop(
        id: String, in base: URL = base, host: HostOS = .current, shell: any ShellRunning = Shell()
    ) async {
        // No directory: the instance is gone, and a helper does not outlive it.
        guard let layout = try? OutsideRunnerLayout(directory: directory(for: id, in: base)) else { return }
        // Of its own, since a cancelled caller needs it done just the same.
        await Task.detached {
            // Before the state is read: a helper that has not written it yet finds this and ends.
            bestEffort(id, "marking the runner as stopped") {
                try Paths.writePrivateFile(Data(), to: layout.stopped)
            }
            if let helper = OutsideRunnerState.read(layout)?.helper {
                if helper.isAlive { kill(helper.pid, SIGTERM) }
                for _ in 0..<200 where helper.isAlive {
                    try? await Task.sleep(for: .milliseconds(100))  // never cancelled in here
                }
                if helper.isAlive {
                    Log.warn(id, "the outside runner's helper did not end; killing it")
                    kill(helper.pid, SIGKILL)
                    while helper.isAlive { try? await Task.sleep(for: .milliseconds(20)) }  // as above
                }
                await helper.endSession()
            }
            if host == .linux { await stopUnit(id: id, shell: shell) }
            await OutsideRunnerReaper(layout: layout).reap()
            layout.removeLink()
            // The helper's own work, unless it was killed.
            await bestEffortAsync(id, "removing the runner's disk") {
                try await OutsideRunnerVolume(layout: layout).remove()
            }
        }.value
    }

    /// Starts the helper with `input`, its runner's name and credential, on stdin. On Linux it gets a unit of its own
    /// where the user's systemd answers (`launchUnit`): the daemon's unit ends every process of its own on a restart.
    private static func launch(
        _ layout: OutsideRunnerLayout, id: String, input: Data, with launcher: Launcher
    ) async throws {
        let cli = try launcher.cli()
        if await startsInUnit(launcher) {
            try await launchUnit(layout, id: id, input: input, cli: cli, shell: launcher.shell)
        } else {
            try launchDetached(layout, input: input, cli: cli)
        }
    }

    /// Starts the helper as nobody's child: the shell in between ends at once, so `launchd` takes it over and it
    /// is neither ended nor left a zombie with this process. It gets the credential over stdin.
    private static func launchDetached(_ layout: OutsideRunnerLayout, input: Data, cli: URL) throws {
        let log = systemOpen(
            layout.helperLog.path, O_WRONLY | O_CREAT | O_TRUNC | O_APPEND | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard log >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let errors = FileHandle(fileDescriptor: log, closeOnDealloc: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", #"exec 3<&0; "$@" <&3 3<&- &"#, "sh", cli.path, OutsideRunnerCommand.command, layout.root.path,
        ]
        process.environment = helperEnvironment()
        process.currentDirectoryURL = layout.root
        let stdin = Pipe()
        process.standardInput = stdin
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        try process.runWithClearSignalMask()
        // Smaller than a pipe's buffer, so this does not wait for the helper.
        try stdin.fileHandleForWriting.write(contentsOf: input)
        try stdin.fileHandleForWriting.close()
    }

    /// What of this process's environment the helper gets.
    static func helperEnvironment(
        _ environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        let kept =
            [
                "PATH", "HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "TART_HOME", "KINHIN_SUPPORT_DIR",
            ] + StepPairings.trialSwitches.values
        return environment.filter { kept.contains($0.key) }
    }

    private static func waitUntilUp(_ layout: OutsideRunnerLayout, _ launcher: Launcher) async throws {
        let deadline = ContinuousClock.now.advanced(by: launcher.patience)
        var up: ContinuousClock.Instant?
        while true {
            let state = OutsideRunnerState.read(layout)
            if let state, state.ended == true || !state.helper.isAlive {
                throw ShellError.launchFailed("Atlassian's runner ended at once.")
            }
            if state?.runnerSince != nil { up = up ?? .now }
            if let up, ContinuousClock.now >= up.advanced(by: launcher.settle) { return }
            guard up != nil || ContinuousClock.now < deadline else {
                throw ShellError.launchFailed("the helper did not start Atlassian's runner.")
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private static func logTail(_ layout: OutsideRunnerLayout, runner: String) -> String {
        [layout.helperLog, layout.root.appendingPathComponent("\(runner)/runner.log")].compactMap { file in
            // A log that was never written has nothing to add.
            guard let data = try? Data(contentsOf: file), !data.isEmpty else { return nil }
            return LogRedactor.tail(String(decoding: data, as: UTF8.self), limit: 600)
        }.joined(separator: "\n")
    }
}
