import Foundation

// OutsideRunner — the helper's start on Linux. The daemon's own systemd unit ends every process in its control group
// when it restarts, so the helper gets a transient unit of the user's systemd, with a control group of its own.
//
// The credential still goes over stdin, but `systemd-run` hands a service none of its own: the unit opens a FIFO as
// stdin instead (`StandardInput=file:`), and this process writes the credential into it once the unit has opened it.
// It never touches a disk, and only the FIFO's path is in the unit, its command line and the journal. `--pipe` would
// pass stdin too, but it keeps `systemd-run` waiting in the daemon's control group for as long as the helper lives.
extension OutsideRunner {
    /// The helper's transient service; nil for an id that cannot name one. A safe id has only characters a unit name
    /// may have, so nothing needs escaping.
    static func unitName(for id: String) -> String? {
        guard GuestHostKeyPins.isSafeInstanceID(id) else { return nil }
        let name = "kinhin-outside-\(id).service"
        // systemd's longest unit name.
        return name.utf8.count <= 255 ? name : nil
    }

    /// The FIFO the unit reads its stdin from. Not in `control`, which the runner's sandbox can reach.
    static func startInput(of layout: OutsideRunnerLayout) -> URL {
        layout.root.appendingPathComponent("start-input")
    }

    /// `systemd-run`'s command line for the helper. Its stdout is dropped and its stderr goes to `helper.log`, as with
    /// the plain start; the journal gets neither.
    static func systemdRunArguments(
        systemdRun: String, unit: String, layout: OutsideRunnerLayout, cli: URL, environment: [String: String]
    ) -> [String] {
        // systemd expands `$` in the arguments after the program, and reads `$$` as one.
        let directory = layout.root.path.replacingOccurrences(of: "$", with: "$$")
        return [
            systemdRun, "--user", "--collect", "--quiet", "--unit", unit, "--property=KillMode=control-group",
            "--property=StandardInput=file:\(startInput(of: layout).path)", "--property=StandardOutput=null",
            "--property=StandardError=append:\(layout.helperLog.path)", "--working-directory=\(layout.root.path)",
        ]
            + environment.sorted { $0.key < $1.key }.map { "--setenv=\($0.key)=\($0.value)" }
            + ["--", cli.path, OutsideRunnerCommand.command, directory]
    }

    /// Whether the helper goes into a unit of its own: on Linux, where the user's systemd answers.
    static func startsInUnit(_ launcher: Launcher) async -> Bool {
        guard launcher.host == .linux else { return false }
        return await launcher.userSystemd(launcher.shell)
    }

    /// Whether a systemd of this user's answers. A host without systemd, or a process outside any login of the user's,
    /// starts the helper the plain way.
    static func userSystemdAnswers(
        shell: any ShellRunning, systemdRun: String? = Paths.findExecutable(named: "systemd-run")
    ) async -> Bool {
        guard systemdRun != nil else { return false }
        // A `systemctl` that cannot be run answers no more than one that fails.
        guard let result = try? await shell.run(Daemon.systemctl + ["show-environment"], cwd: nil, timeout: 10) else {
            return false
        }
        return result.succeeded
    }

    /// Starts the helper in a transient unit and hands it `input` through `startInput`.
    static func launchUnit(
        _ layout: OutsideRunnerLayout, id: String, input: Data, cli: URL, shell: any ShellRunning,
        patience: Duration = .seconds(30)
    ) async throws {
        guard let unit = unitName(for: id) else {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: "its name cannot name a systemd unit")
        }
        // Emptied here, since the unit only appends to it.
        let log = systemOpen(layout.helperLog.path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard log >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        _ = systemClose(log)
        let fifo = startInput(of: layout)
        // One a killed start left behind; the folder is this instance's own.
        unlink(fifo.path)
        guard mkfifo(fifo.path, 0o600) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { unlink(fifo.path) }
        // Alongside `systemd-run`, which may return before or after the unit opens its stdin.
        let feeding = Task { try await feed(input, through: fifo, patience: patience) }
        let arguments = systemdRunArguments(
            systemdRun: Paths.findExecutable(named: "systemd-run") ?? "/usr/bin/systemd-run", unit: unit,
            layout: layout, cli: cli, environment: helperEnvironment())
        let started: ShellResult
        do {
            started = try await shell.run(arguments, cwd: nil, timeout: 30)
        } catch {
            feeding.cancel()
            _ = try? await feeding.value  // cancelled: its error is this one's consequence
            throw error
        }
        guard started.succeeded else {
            feeding.cancel()
            _ = try? await feeding.value  // as above
            throw ShellError.launchFailed("systemd-run could not start the helper: \(started.failureExcerpt)")
        }
        try await feeding.value
    }

    /// Writes `input` into the FIFO once a reader has it open, and closes it: the reader then reads to its end.
    static func feed(_ input: Data, through fifo: URL, patience: Duration) async throws {
        // A reader that goes away in between must fail the write, not end this process.
        signal(SIGPIPE, SIG_IGN)
        let deadline = ContinuousClock.now.advanced(by: patience)
        while true {
            // Without a reader, a non-blocking open fails with ENXIO rather than waiting for one.
            let fd = systemOpen(fifo.path, O_WRONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
            if fd >= 0 {
                defer { _ = systemClose(fd) }
                _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) & ~O_NONBLOCK)
                guard OutsideRunnerFrame.writeAll(input, to: fd) else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EPIPE)
                }
                return
            }
            guard errno == ENXIO else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            guard ContinuousClock.now < deadline else {
                throw ShellError.launchFailed("the helper's unit did not read its credential.")
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    /// Ends what is left of the helper's unit; nothing when there is none.
    static func stopUnit(id: String, shell: any ShellRunning) async {
        guard let unit = unitName(for: id) else { return }
        // "Not loaded" is the usual answer: the unit ends with its helper, and a plain start has none.
        _ = try? await shell.run(Daemon.systemctl + ["stop", unit], cwd: nil, timeout: 120)
    }
}
