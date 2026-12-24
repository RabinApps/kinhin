import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// The process behind one outside runner: `kinhin __outside-runner <directory>`, started by `OutsideRunner.start`.
/// Reads the runner's name and its credential from stdin, runs Atlassian's runner in its sandbox and serves its
/// shims. It ends with the runner, and the other way round.
struct OutsideRunnerHelper: Sendable {
    let layout: OutsideRunnerLayout
    let spec: OutsideRunner.Spec
    let runner: String
    let credential: OutsideRunnerCredential
    let cli: URL
    /// Seatbelt on a Mac, bubblewrap on Linux.
    var host: HostOS = .current

    static let runnerLogBytes: UInt64 = 5 * 1024 * 1024
    /// The helper's own log, `helper.log`, and as much again in the one before it.
    static let helperLogBytes: UInt64 = 1024 * 1024

    init(directory: URL, input: Data, cli: URL) throws {
        layout = try OutsideRunnerLayout(directory: directory)
        spec = try JSONDecoder().decode(OutsideRunner.Spec.self, from: Data(contentsOf: layout.spec))
        let lines = String(decoding: input, as: UTF8.self).split(separator: "\n").map(String.init)
        guard lines.count == 2, GuestHostKeyPins.isSafeInstanceID(lines[0]),
            GuestHostKeyPins.isSafeInstanceID(spec.id)
        else { throw OutsideRunnerRequest.Refused(what: "a start without a runner name and its credential") }
        runner = lines[0]
        credential = try OutsideRunnerCredential(bundle: lines[1])
        LogRedactor.registerSecret(lines[1])
        LogRedactor.registerSecret(credential.secret)
        self.cli = cli
    }

    /// Returns when the runner has ended or the helper was told to.
    func run() async throws {
        // Its own session, so nothing that ends the daemon's processes reaches it, and its children are known by it.
        _ = setsid()
        let lock = try FileLock(url: layout.lock, wait: false)
        defer { withExtendedLifetime(lock) {} }
        guard let own = OutsideRunnerProcess(pid: getpid()) else { throw POSIXError(.ESRCH) }
        var state = OutsideRunnerState(helper: own, runnerSince: nil)
        try state.write(layout)
        // After the state is written: whoever stops this instance either sees this process or is seen by it.
        guard !isStopped else { return }

        let asked = OneShotSignal()
        let signals = [SIGTERM, SIGINT, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number)
            source.setEventHandler { asked.fire() }
            source.resume()
            return source
        }
        defer { signals.forEach { $0.cancel() } }

        let volume = OutsideRunnerVolume(layout: layout)
        do {
            try await prepareFolders(volume: volume)
            // On Linux the runner has a network of its own, and reaches the relay through its socket.
            let relay = try OutsideRunnerTunnel(
                vm: spec.id, unixSocket: host == .linux ? layout.link.appendingPathComponent("control/relay") : nil)
            // After the runner has ended, so that it can still tell Bitbucket.
            defer { relay.close() }
            try await serve(relay: relay, own: own, state: &state, asked: asked)
        } catch {
            await remove(volume)
            throw error
        }
        await remove(volume)
    }

    /// Starts the runner on its own disk and serves it until it ends or the helper is told to.
    private func serve(
        relay: OutsideRunnerTunnel, own: OutsideRunnerProcess, state: inout OutsideRunnerState,
        asked: OneShotSignal
    ) async throws {
        let program = try prepareSandbox(relayPort: relay.port)
        let vm = AtlassianTartFrontEnd(
            spec: spec, shares: OutsideRunnerShares(layout: layout, runnerFolder: credential.folder),
            environment: try environment(), tools: tools())
        let broker = try OutsideRunnerBroker(socket: layout.link.path + "/control/broker", vm: spec.id) {
            try await vm.perform($0, output: $1)
        }
        let java = try OutsideRunnerJava.start(
            program,
            log: OutsideRunner.logFile(for: spec.id, runner: runner, in: layout.root.deletingLastPathComponent()))
        let sandbox: OutsideRunnerProcess?
        do {
            sandbox = try await recordSandbox(of: java)
        } catch {
            broker.close()
            await java.end()
            await vm.close()
            throw error
        }
        state.runnerSince = Date()
        try state.write(layout)
        Log.info(spec.id, "started Atlassian's runner '\(runner)' outside the VM")

        let upkeep = Task {
            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(1800))
                bestEffort(spec.id, "renewing the runner's folder link") { try layout.renewLink() }
            }
        }
        let byItself = await Self.first(java.ended, asked)
        upkeep.cancel()
        broker.close()
        if byItself {
            Log.warn(spec.id, "Atlassian's runner ended by itself (exit \(java.status))")
            state.ended = true
            let last = state
            bestEffort(spec.id, "noting that the runner ended") { try last.write(layout) }
        }
        async let javaEnd: Void = java.end(sandbox: sandbox?.pid)
        // Nobody stops a runner that ended by itself soon, and its VM would go on.
        if byItself { await vm.removeEverything() }
        await vm.close()
        await javaEnd
        await own.endSession()
    }

    /// After everything that could have a file open on it has ended.
    private func remove(_ volume: OutsideRunnerVolume) async {
        await bestEffortAsync(spec.id, "removing the runner's disk") {
            try await withoutCancellation { try await volume.remove() }
        }
    }

    private var isStopped: Bool { FileManager.default.fileExists(atPath: layout.stopped.path) }

    /// True when `runner` came first.
    private static func first(_ runner: OneShotSignal, _ asked: OneShotSignal) async -> Bool {
        let either = OneShotSignal()
        let byItself = Locked(true)
        Task {
            await runner.wait()
            either.fire()
        }
        Task {
            await asked.wait()
            byItself.withLock { $0 = false }
            either.fire()
        }
        await either.wait()
        return byItself.withLock { $0 }
    }

    /// The runner package, resolved.
    private var program: URL {
        get throws {
            guard let program = OutsideRunnerLayout.resolved(URL(fileURLWithPath: spec.program, isDirectory: true))
            else {
                throw TartError.outsideRunnerUnavailable(vm: spec.id, reason: "the Bitbucket runner is missing")
            }
            return program
        }
    }

    /// The instance's disk and the folders on it, the link, the shims and Atlassian's configuration: all the
    /// runner's sandbox needs but the relay's port.
    private func prepareFolders(volume: OutsideRunnerVolume) async throws {
        _ = try program
        // A start after a stop finds the last runner's files. The new disk is empty.
        for old in [layout.home, layout.control] {
            try RunDirectory.remove(old)
        }
        try await volume.create(limit: OutsideRunnerDiskLimit(spec, layout: layout).limit)
        let logs = layout.root.appendingPathComponent(runner, isDirectory: true)
        let runnerWork = layout.work.appendingPathComponent(credential.folder)
        // On Linux the sandbox mounts each share onto itself, so they must be there before it starts.
        let shares =
            host == .linux
            ? OutsideRunnerRequest.shareNames.sorted().map { runnerWork.appendingPathComponent($0) } : []
        for folder in [layout.work, runnerWork, layout.temporary, layout.home, layout.control, logs] + shares {
            try Paths.createPrivateDirectory(folder)
        }
        try layout.renewLink()
        try OutsideRunnerReaper(layout: layout).prepare()
        try OutsideRunnerShims.install(layout, cli: cli)
        try Paths.writePrivateFile(Data(OutsideRunnerProgram.logback.utf8), to: layout.logback)
    }

    /// Writes what the sandbox needs that names the relay's port, and returns how the runner starts in it.
    private func prepareSandbox(relayPort: UInt16) throws -> OutsideRunnerProgram {
        let program = try self.program
        var start = OutsideRunnerProgram(
            layout: layout, program: program, credential: credential, relayPort: relayPort, host: host)
        if host == .linux {
            let tools = try bubblewrapTools()
            start.bubblewrap = tools
            try OutsideRunnerBubblewrap(
                layout: layout, program: program, runnerFolder: credential.folder, relayPort: relayPort,
                tools: tools
            ).writeFiles()
        } else {
            let sandbox = OutsideRunnerSandbox(
                layout: layout, program: program, runnerFolder: credential.folder, relayPort: relayPort)
            try Paths.writePrivateFile(Data(try sandbox.profile().utf8), to: layout.profile)
        }
        return start
    }

    /// Bubblewrap, socat, and the shims' copy of `kinhin`, which confines itself (`OutsideRunnerExecCommand`).
    private func bubblewrapTools() throws -> OutsideRunnerBubblewrap.Tools {
        guard let bubblewrap = Paths.findExecutable(named: "bwrap"),
            let socat = Paths.findExecutable(named: "socat")
        else {
            throw TartError.outsideRunnerUnavailable(
                vm: spec.id, reason: "bubblewrap and socat must be installed: sudo apt-get install bubblewrap socat")
        }
        return OutsideRunnerBubblewrap.Tools(
            bubblewrap: bubblewrap, socat: socat,
            cli: layout.shims.appendingPathComponent(OutsideRunnerShims.relay).path)
    }

    /// On Linux, notes the first process of bubblewrap's sandbox, so that `OutsideRunnerReaper` ends it whatever
    /// becomes of this helper; nil on a Mac.
    private func recordSandbox(of java: OutsideRunnerJava) async throws -> OutsideRunnerProcess? {
        guard host == .linux else { return nil }
        guard let bubblewrap = OutsideRunnerProcess(pid: java.pid) else {
            throw TartError.outsideRunnerUnavailable(vm: spec.id, reason: "bubblewrap ended at once")
        }
        return try await OutsideRunnerReaper(layout: layout).recordChild(ofBubblewrap: bubblewrap)
    }

    private func environment() throws -> any StepEnvironment {
        let (shell, id) = (SSHExecutor(), spec.id)
        return try StepEnvironments.make(spec) { output in
            guard let output else { return shell }
            let relay = SSHExecutor(shell: OutsideRunnerRelayShell(output: output))
            relay.requireHostKeyPin(vm: id)
            return relay
        }
    }

    private func tools() -> AtlassianTartFrontEnd.Tools {
        AtlassianTartFrontEnd.Tools(
            disk: OutsideRunnerDiskLimit(spec, layout: layout), sweep: { try await sweep() })
    }

    /// Runs in the runner's own sandbox, so that no link in there can lead the removal astray. What the runner keeps
    /// outside its five folders belongs to no step.
    private func sweep() async throws {
        let keep = OutsideRunnerRequest.shareNames.sorted().joined(separator: "|")
        let script = """
            shopt -s dotglob nullglob
            for entry in "$1"/*; do rm -rf "$entry"; done
            for entry in "$2"/*; do case "${entry##*/}" in \(keep)) ;; *) rm -rf "$entry" ;; esac; done
            """
        let folder = layout.work.appendingPathComponent(credential.folder)
        let command: [String]
        if host == .linux {
            let sandbox = OutsideRunnerBubblewrap(
                layout: layout, program: try program, runnerFolder: credential.folder, relayPort: 0,
                tools: try bubblewrapTools())
            command =
                [sandbox.launcher]
                + (try sandbox.scriptArguments(script, [layout.temporary.path, folder.path]))
        } else {
            command = [
                OutsideRunnerSandbox.launcher, "-f", layout.profile.path, "/bin/bash", "-c", script, "bash",
                layout.temporary.path, folder.path,
            ]
        }
        let result = try await Shell().run(command, cwd: layout.home, timeout: 60)
        guard result.succeeded else {
            throw TartError.outsideRunnerUnavailable(vm: spec.id, reason: "cleaning up after a step failed")
        }
    }
}

/// The hidden commands of an outside runner, for `kinhin`'s `main`.
public enum OutsideRunnerCommand {
    public static let command = "__outside-runner"

    /// Runs the helper for the instance in the directory named by `arguments`; the result is the exit status.
    public static func run(_ arguments: [String]) async -> Int32 {
        do {
            guard arguments.count == 1 else { throw OutsideRunnerRequest.Refused(what: "a start by hand") }
            let directory = URL(fileURLWithPath: arguments[0], isDirectory: true)
            // Its stderr is `helper.log` too, which nothing would keep small: the runner can have a line logged
            // with every call it makes.
            try Log.logOnly(
                to: try OutsideRunnerLayout(directory: directory).helperLog,
                maxBytes: OutsideRunnerHelper.helperLogBytes)
            // At most a name and a credential.
            let input = try FileHandle.standardInput.read(upToCount: 16 * 1024) ?? Data()
            let helper = try OutsideRunnerHelper(
                directory: directory, input: input,
                cli: try OutsideRunner.Launcher.currentCLI())
            try await helper.run()
            return 0
        } catch {
            Log.error("outside-runner", error.localizedDescription)
            return 1
        }
    }
}
