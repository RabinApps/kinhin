import Foundation

/// A step's environment as a Docker container on a Linux host, started from the pool's image with exactly the flags
/// and firewall a `strict` Docker runner gets (`LinuxContainerCLI`: `ContainerHardening`, `GuestFirewall`), and deleted
/// afterwards. Commands run through `docker exec`: no SSH server, host key or address is needed. Never on macOS, where
/// every Docker container shares one VM (`StrictRefusal.docker(isMacOSHost:)`).
///
/// No pool flags and no Docker inside: a step gets nothing that widens a `strict` container. Its folders are bind
/// mounts where the front end asks for them. kinhin's images run as root, so after every command the step's folders
/// are handed back to this host's user, as whom the runner reads and deletes them; `destroy` does it once more from a
/// throwaway container before the step's own goes.
struct DockerStepEnvironment: StepEnvironment {
    let id: String
    /// The pool's image, size and platform.
    let runtime: DockerRuntime
    let bootTimeout: Int
    /// How long the image may be away: `kinhin image prepare` replaces it in another process.
    var imageWindow: Duration = .seconds(120)
    var interval: Duration = .seconds(1)
    /// The shell for a command whose output streams as it comes.
    var streaming: @Sendable (any StepOutput) -> any ShellRunning = { OutsideRunnerRelayShell(output: $0) }
    /// Whom the step's folders are handed back to: the user the runner runs as.
    var hostUID: UInt32 = getuid()
    var hostGID: UInt32 = getgid()
    /// Counts the starts, so a step's address is not the one before's.
    private let starts = Locked(0)
    /// The running step's mounts, which every hand-back covers.
    private let mounts = Locked<[StepMount]>([])

    var kind: StepEnvironmentKind { .docker }

    init(id: String, runtime: DockerRuntime, bootTimeout: Int) {
        self.id = id
        self.runtime = runtime
        self.bootTimeout = bootTimeout
    }

    /// Strict: hardened and firewalled, no toolchain cache.
    static let route = RepoRoute(
        repo: "", image: "", ephemeral: true, bootTimeout: 0,
        isolation: IsolationPolicy.make(.strict, explicit: false))

    /// `--mount type=bind,source=…,target=…`, which fails on a source that is not there rather than making it as root.
    /// Refused for a path the flag cannot carry (its fields are comma-separated and may be quoted) or one that is not
    /// absolute.
    static func mountFlags(_ mounts: [StepMount]) throws -> [String] {
        try mounts.flatMap { mount -> [String] in
            let unsafe: (String) -> Bool = { path in
                !path.hasPrefix("/")
                    || path.unicodeScalars.contains {
                        $0.value < 32 || $0.value == 127 || ",\"'".unicodeScalars.contains($0)
                    }
            }
            guard !unsafe(mount.hostPath), !unsafe(mount.guestPath) else {
                throw OutsideRunnerRequest.Refused(what: "a container mount at '\(mount.guestPath.prefix(200))'")
            }
            return ["--mount", "type=bind,source=\(mount.hostPath),target=\(mount.guestPath)"]
        }
    }

    /// Gives `paths` and everything below them to `uid`:`gid`. Links are changed themselves, never what they point at.
    static func chownCommand(uid: UInt32, gid: UInt32, paths: [String]) -> [String] {
        ["chown", "-R", "-h", "\(uid):\(gid)", "--"] + paths
    }

    func prepare() async throws {
        let forms = Set(LinuxContainerCLI.referenceForms(runtime.image))
        let deadline = ContinuousClock.now.advanced(by: imageWindow)
        while try await forms.isDisjoint(with: runtime.cli.listImageNames()) {
            guard ContinuousClock.now < deadline else {
                throw TartError.outsideRunnerUnavailable(
                    vm: id, reason: "there is no Docker image '\(runtime.image)': kinhin image prepare --docker")
            }
            try await Task.sleep(for: interval)
        }
        try Task.checkCancellation()
    }

    func start(mounts: [StepMount], admit: @Sendable (StepSystem) throws -> Void) async throws -> StepEnvironmentHandle
    {
        let flags = try Self.mountFlags(mounts)
        // Removes one its firewall does not hold in.
        try await runtime.cli.provision(id: id, route: Self.route, extraRunFlags: flags)
        self.mounts.withLock { $0 = mounts }
        let uname = try await run("uname -s\n", shell: runtime.shell, timeout: TimeInterval(max(bootTimeout, 30)))
        guard uname.succeeded else {
            throw ContainerManagerError.commandFailed(what: "docker: exec in \(id)", stderr: uname.failureExcerpt)
        }
        guard let system = StepSystem(uname: uname.stdout), system == .linux else {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: "the step's container is not Linux")
        }
        try admit(system)
        let count = starts.withLock { count -> Int in
            count += 1
            return count
        }
        return StepEnvironmentHandle(address: Self.address(count), system: system)
    }

    /// From TEST-NET-1 (RFC 5737), which no packet goes to: the runner only hands it back to the helper.
    static func address(_ count: Int) -> String { AppleContainerStepEnvironment.address(count) }

    /// The shares are mounted by `start`.
    func mountCommands(for system: StepSystem, root: String) -> String { "" }

    /// The script's own result, after the step's folders are handed back.
    func exec(
        _ script: String, in environment: StepEnvironmentHandle, output: (any StepOutput)?, timeout: TimeInterval
    ) async throws -> ShellResult {
        let result = try await run(script, shell: output.map(streaming) ?? runtime.shell, timeout: timeout)
        try await handBack()
        return result
    }

    /// The janitor first, once nothing of the step runs any more, then the step's container. One that is not there is
    /// success; a janitor that failed is thrown once the container is gone.
    func destroy(force: Bool) async throws {
        let held = mounts.withLock { $0 }
        var failure: (any Error)?
        if !held.isEmpty {
            // Else a process the step left could write another root-owned file after the janitor.
            await kill()
            do {
                try await janitor(held)
                mounts.withLock { $0 = [] }
            } catch {
                failure = error
            }
        }
        // `--force` either way: a container gets no time to go on writing.
        try await runtime.cli.teardown(id: id)
        if let failure { throw failure }
    }

    // MARK: - Handing the files back

    /// As root in the step's container. A failure is logged, as the step's result still stands and `destroy` tries
    /// again, unless the container is gone.
    private func handBack() async throws {
        let paths = mounts.withLock { $0 }.map(\.guestPath)
        guard !paths.isEmpty else { return }
        let result = try await runtime.shell.run(
            [runtime.bin, "exec", "--user", "0", id] + Self.chownCommand(uid: hostUID, gid: hostGID, paths: paths),
            cwd: nil, timeout: 600)
        guard !result.succeeded else { return }
        if Self.isGone(result) {
            throw TartError.outsideRunnerUnavailable(
                vm: id, reason: "the step's container is gone, its files still root's: \(result.failureExcerpt)")
        }
        Log.warn(id, "handing the step's files to this host's user failed: \(result.failureExcerpt)")
    }

    /// Stops the step's container. One that is not there, or not running, is stopped already.
    private func kill() async {
        await bestEffortAsync(id, "stopping the step's container") {
            let result = try await runtime.shell.run([runtime.bin, "kill", id], cwd: nil, timeout: 60)
            guard result.succeeded || Self.isGone(result) else {
                throw ContainerManagerError.commandFailed(what: "docker: kill \(id)", stderr: result.failureExcerpt)
            }
        }
    }

    /// A throwaway container from the same image, with the step's folders, no network and only the capabilities
    /// `chown` needs: what the step's container left root's, or started after the last command, goes back to this
    /// host's user.
    private func janitor(_ held: [StepMount]) async throws {
        let argv =
            [runtime.bin, "run", "--rm", "--pull", "never", "--network", "none", "--cap-drop", "ALL"]
            + ["CHOWN", "DAC_OVERRIDE", "FOWNER"].flatMap { ["--cap-add", $0] }
            + ["--security-opt", "no-new-privileges", "--user", "0:0"] + (try Self.mountFlags(held))
            + [runtime.image] + Self.chownCommand(uid: hostUID, gid: hostGID, paths: held.map(\.guestPath))
        let result = try await runtime.shell.run(argv, cwd: nil, timeout: 600)
        guard result.succeeded else {
            throw ContainerManagerError.commandFailed(
                what: "docker: handing \(id)'s step files to this host's user", stderr: result.failureExcerpt)
        }
    }

    /// Whether `docker exec` failed because the container is not there or not running.
    private static func isGone(_ result: ShellResult) -> Bool {
        ["no such container", "is not running"].contains { result.stderr.localizedCaseInsensitiveContains($0) }
    }

    /// The script goes over stdin, out of any argument list.
    private func run(_ script: String, shell: any ShellRunning, timeout: TimeInterval) async throws -> ShellResult {
        try await shell.run(
            [runtime.bin, "exec", "-i", id, "/bin/sh", "-s"], input: Data(script.utf8), cwd: nil, timeout: timeout)
    }
}
