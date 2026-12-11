import Foundation

// `kinhin update`: hands brew and npm installs to their owner, runs the verified install script for the rest, then
// restarts the daemon with the new binary.
extension SelfUpdate {
    public struct Options: Sendable {
        /// Only report what is available.
        let checkOnly: Bool
        /// Go ahead even when the running app may own the fleet; passed on to `install.sh` and `daemon restart`.
        let force: Bool
        /// `--version`, the release to move to; nil means the latest.
        let version: String?

        public init(checkOnly: Bool = false, force: Bool = false, version: String? = nil) {
            self.checkOnly = checkOnly
            self.force = force
            self.version = version
        }
    }

    /// How an update ended, for the exit code.
    public enum Outcome: Equatable, Sendable {
        case upToDate
        case updated
        /// `--check` found another version to move to.
        case available
        /// An unmanaged copy: nothing was changed.
        case unmanaged
    }

    /// This copy, and what an update touches on the machine; tests supply their own.
    public struct Context: Sendable {
        var source: InstallSource
        /// The running binary, symlinks resolved.
        var executable: String
        var binDirectory: String?
        var current = kinhinVersion.current
        var environment = ProcessInfo.processInfo.environment
        var daemonInstalled: Bool
        /// `RunningApp.mayOwnEngine`.
        var appMayOwnEngine: @Sendable (_ app: String) async -> Bool
        /// Runs a command attached to the terminal and returns its exit status.
        var run: @Sendable (_ argv: [String], _ environment: [String: String]) async throws -> Int32
        /// The version the binary at a path reports; nil when it cannot say.
        var installedVersion: @Sendable (String) async -> String?
        var findExecutable: @Sendable (String) -> String? = { Paths.findExecutable(named: $0) }
        var say: @Sendable (String) -> Void
        /// Where the verified installer waits to be run: not the temporary directory, which sandboxed tasks of some
        /// profiles can write.
        var stagingDirectory: URL = Paths.stateDirectory

        public static func live(say: @escaping @Sendable (String) -> Void) throws -> Context {
            let executable = try InstallSource.currentExecutable()
            let environment = ProcessInfo.processInfo.environment
            return Context(
                source: InstallSource.detect(executable: executable), executable: executable,
                binDirectory: InstallSource.binDirectory(
                    executable: executable, invoked: CommandLine.arguments.first ?? "",
                    searchPath: environment["PATH"] ?? ""),
                environment: environment, daemonInstalled: Daemon.agentPlistURL != nil,
                appMayOwnEngine: { await RunningApp.mayOwnEngine(app: $0) },
                run: { try await SelfUpdate.runAttached($0, environment: $1) },
                installedVersion: { await SelfUpdate.reportedVersion(of: $0) }, say: say)
        }
    }

    /// How to get a newer release into a copy kinhin does not manage.
    static func unmanagedHint(executable: String) -> String {
        "kinhin at \(executable) was not installed by anything kinhin can update, so nothing was changed.\n"
            + "Update it the way you installed it (git pull and rebuild, or your package manager), or install a "
            + "release:\n  curl -fsSL \(defaultBase)/latest/download/install.sh | bash"
    }

    public func update(_ options: Options, in context: Context) async throws -> Outcome {
        let pinned = try options.version.map { text in
            guard let version = ReleaseVersion(text) else { throw UpdateError.notAVersion(text) }
            return version
        }
        if options.checkOnly { return try await check(pinned, in: context) }

        switch context.source {
        case .unmanaged:
            context.say(Self.unmanagedHint(executable: context.executable))
            return .unmanaged
        case .cask(let app, let prefix):
            try Self.refuseVersion(pinned, owner: "Homebrew")
            try await refuseOverAFleet(app: app, force: options.force, in: context)
            try await delegate(
                [brew(prefix, context), "upgrade", "--cask", "--greedy", "kinhin"], in: context)
        case .formula(let prefix):
            try Self.refuseVersion(pinned, owner: "Homebrew")
            try await delegate([brew(prefix, context), "upgrade", "kinhin-cli"], in: context)
        case .npm(let prefix, let package):
            let npm = try tool("npm", beside: prefix, context)
            try await delegate(
                [npm, "install", "--global", "--prefix", prefix, "\(package)@\(pinned?.description ?? "latest")"],
                nodeFolder: prefix + "/bin", in: context)
        case .app, .managed:
            guard try await install(pinned, force: options.force, in: context) else { return .upToDate }
            try await restartDaemon(force: options.force, in: context)
            return .updated
        }

        let newBinary = Daemon.stableBinaryPath(context.executable)
        if await context.installedVersion(newBinary) == context.current {
            context.say("kinhin \(context.current) is already installed")
            return .upToDate
        }
        try await restartDaemon(force: options.force, in: context)
        return .updated
    }

    private func check(_ pinned: ReleaseVersion?, in context: Context) async throws -> Outcome {
        let found = try await release(pinned).version
        let current = ReleaseVersion(context.current)
        // `--version` asks about moving to that release, older or newer; the latest only counts when newer.
        let differs = pinned != nil ? found != current : current.map { found > $0 } ?? true
        guard differs else {
            context.say("kinhin \(context.current) is up to date (latest: \(found))")
            return .upToDate
        }
        let command = context.source == .unmanaged ? "see: kinhin update" : "run: kinhin update"
        context.say(
            "kinhin \(found) is available (this is \(context.current), installed as \(context.source.name)) — "
                + command)
        return .available
    }

    // MARK: - Script installs

    /// Runs the release's install script over this copy; false when there is nothing to install.
    private func install(_ pinned: ReleaseVersion?, force: Bool, in context: Context) async throws -> Bool {
        let release = try await release(pinned)
        if pinned == nil, let current = ReleaseVersion(context.current) {
            if release.version < current {
                throw UpdateError.downgrade(current: context.current, latest: release.version.description)
            }
            if release.version == current {
                context.say("kinhin \(context.current) is up to date")
                return false
            }
        }
        let script = try await installScript(of: release)
        let folder = context.stagingDirectory
            .appendingPathComponent("kinhin-update-\(UUID().uuidString)", isDirectory: true)
        try Paths.createPrivateDirectory(folder)
        defer {
            bestEffort("update", "removing the downloaded installer") {
                try FileManager.default.removeItem(at: folder)
            }
        }
        let file = folder.appendingPathComponent("install.sh")
        try script.write(to: file)

        var environment = context.environment
        for name in ["INSTALL_DIR", "BIN_DIR", "KINHIN_DATA_DIR", "KINHIN_VERSION"] { environment[name] = nil }
        environment["BIN_DIR"] = context.binDirectory
        // install.sh downloads and checks the release below `TMPDIR`, before it installs it.
        environment["TMPDIR"] = folder.path
        var argv = ["/bin/bash", file.path, release.version.tag]
        switch context.source {
        case .app(let app):
            // Checked here too: a release asked for by `--version` brings its own install.sh.
            try await refuseOverAFleet(app: app, force: force, in: context)
            environment["INSTALL_DIR"] = URL(fileURLWithPath: app).deletingLastPathComponent().path
            if force { argv.append("--force") }
        case .managed(let dataDirectory):
            environment["KINHIN_DATA_DIR"] = dataDirectory
            argv.append("--cli-only")
        case .cask, .formula, .npm, .unmanaged:
            return false
        }
        context.say("installing kinhin \(release.version)")
        let status = try await context.run(argv, environment)
        guard status == 0 else { throw UpdateError.commandFailed(command: "install.sh", status: status) }
        return true
    }

    private func refuseOverAFleet(app: String, force: Bool, in context: Context) async throws {
        guard !force else { return }
        if await context.appMayOwnEngine(app) { throw UpdateError.appMayOwnEngine }
    }

    // MARK: - Package managers

    private static func refuseVersion(_ pinned: ReleaseVersion?, owner: String) throws {
        guard pinned == nil else {
            throw UpdateError.unsupported("\(owner) installed this copy and cannot install a chosen version")
        }
    }

    private func tool(_ name: String, beside prefix: String, _ context: Context) throws -> String {
        let local = "\(prefix)/bin/\(name)"
        if FileManager.default.isExecutableFile(atPath: local) { return local }
        guard let found = context.findExecutable(name) else {
            throw UpdateError.unsupported("\(name) was not found; update kinhin with it by hand")
        }
        return found
    }

    private func brew(_ prefix: String, _ context: Context) throws -> String {
        try tool("brew", beside: prefix, context)
    }

    /// Runs the owner's upgrade. `nodeFolder` goes first on PATH: npm is a script that finds `node` there.
    private func delegate(_ argv: [String], nodeFolder: String? = nil, in context: Context) async throws {
        var environment = context.environment
        if let nodeFolder {
            environment["PATH"] = [nodeFolder, environment["PATH"]].compactMap { $0 }.joined(separator: ":")
        }
        context.say("running: \(argv.joined(separator: " "))")
        let status = try await context.run(argv, environment)
        guard status == 0 else {
            throw UpdateError.commandFailed(command: argv.joined(separator: " "), status: status)
        }
    }

    // MARK: - Daemon

    /// The new binary restarts the daemon: this process still reports the old version.
    private func restartDaemon(force: Bool, in context: Context) async throws {
        guard context.daemonInstalled else { return }
        let binary: String
        if case .app(let app) = context.source {
            binary = app + "/Contents/Resources/bin/kinhin"
        } else if case .cask(let app, _) = context.source {
            binary = app + "/Contents/Resources/bin/kinhin"
        } else {
            binary = Daemon.stableBinaryPath(context.executable)
        }
        context.say("restarting the daemon")
        let argv = [binary, "daemon", "restart"] + (force ? ["--force"] : [])
        guard try await context.run(argv, context.environment) == 0 else { throw UpdateError.restartFailed }
    }

    // MARK: - Processes

    /// Runs `argv` on this terminal, so an installer's progress and prompts show as they happen.
    static func runAttached(_ argv: [String], environment: [String: String]) async throws -> Int32 {
        guard let first = argv.first else { throw ShellError.launchFailed("empty argv") }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: first)
        process.arguments = Array(argv.dropFirst())
        process.environment = environment
        // The termination handler, not `waitUntilExit`, which on Linux can never return.
        let exit = OneShotSignal()
        process.terminationHandler = { _ in exit.fire() }
        do {
            try process.runWithClearSignalMask()
        } catch {
            throw ShellError.launchFailed("\(first): \(error.localizedDescription)")
        }
        await exit.wait()
        return process.terminationStatus
    }

    /// The version `<binary> version` prints ("kinhin X.Y.Z").
    static func reportedVersion(of binary: String, shell: ShellRunning = Shell()) async -> String? {
        do {
            let result = try await shell.run([binary, "version"], cwd: nil, timeout: 20)
            guard result.succeeded else { return nil }
            return result.stdout.split(whereSeparator: \.isWhitespace).last.map(String.init)
        } catch {
            Log.debug("update", "could not ask \(binary) its version: \(error.localizedDescription)")
            return nil
        }
    }
}
