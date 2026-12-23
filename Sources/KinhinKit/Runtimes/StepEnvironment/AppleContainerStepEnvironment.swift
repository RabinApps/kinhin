import Foundation

/// A step's environment as an Apple container: its own lightweight VM and Linux kernel, started from the pool's image
/// with exactly the flags, firewall and private network a `strict` Apple container runner gets (`LinuxContainerCLI`),
/// and deleted afterwards. Commands run through `container exec`: no SSH server, host key or address is needed.
///
/// No pool `flags:` and no Docker: a step gets nothing that widens a `strict` container. Its folders are bind mounts
/// where the front end asks for them (paths with spaces are fine; checked by hand with `container` 1.7).
struct AppleContainerStepEnvironment: StepEnvironment {
    let id: String
    /// The pool's image, size and platform; its Docker and `flags:` are never used here.
    let runtime: AppleContainerRuntime
    let bootTimeout: Int
    /// How long the image may be away: `kinhin image prepare` replaces it in another process.
    var imageWindow: Duration = .seconds(120)
    var interval: Duration = .seconds(1)
    /// The shell for a command whose output streams as it comes.
    var streaming: @Sendable (any StepOutput) -> any ShellRunning = { OutsideRunnerRelayShell(output: $0) }
    /// Counts the starts, so a step's address is not the one before's.
    private let starts = Locked(0)

    var kind: StepEnvironmentKind { .appleContainer }

    init(id: String, runtime: AppleContainerRuntime, bootTimeout: Int) {
        self.id = id
        self.runtime = runtime
        self.bootTimeout = bootTimeout
    }

    /// Strict: hardened, firewalled, on a network of its own, no toolchain cache.
    static let route = RepoRoute(
        repo: "", image: "", ephemeral: true, bootTimeout: 0,
        isolation: IsolationPolicy.make(.strict, explicit: false))

    /// `--volume host:guest`, refused for a path the flag cannot carry or a guest path that is not absolute.
    static func volumeFlags(_ mounts: [StepMount]) throws -> [String] {
        try mounts.flatMap { mount -> [String] in
            let unsafe: (String) -> Bool = { path in
                path.contains(":") || path.unicodeScalars.contains { $0.value < 32 } || !path.hasPrefix("/")
            }
            guard !unsafe(mount.hostPath), !unsafe(mount.guestPath) else {
                throw OutsideRunnerRequest.Refused(what: "a container mount at '\(mount.guestPath.prefix(200))'")
            }
            return ["--volume", "\(mount.hostPath):\(mount.guestPath)"]
        }
    }

    func prepare() async throws {
        let forms = Set(LinuxContainerCLI.referenceForms(runtime.image))
        let deadline = ContinuousClock.now.advanced(by: imageWindow)
        while try await forms.isDisjoint(with: runtime.listedImageNames()) {
            guard ContinuousClock.now < deadline else {
                throw TartError.outsideRunnerUnavailable(
                    vm: id, reason: "there is no container image '\(runtime.image)': kinhin image prepare")
            }
            try await Task.sleep(for: interval)
        }
        try Task.checkCancellation()
    }

    func start(mounts: [StepMount], admit: @Sendable (StepSystem) throws -> Void) async throws -> StepEnvironmentHandle
    {
        let volumes = try Self.volumeFlags(mounts)
        // Gives up the network it made when the container does not start, and removes one its firewall does not hold.
        try await runtime.cli.provision(id: id, route: Self.route, extraRunFlags: volumes)
        let uname = try await run("uname -s\n", shell: runtime.shell, timeout: TimeInterval(max(bootTimeout, 30)))
        guard uname.succeeded else {
            throw ContainerManagerError.commandFailed(what: "container: exec in \(id)", stderr: uname.failureExcerpt)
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
    static func address(_ count: Int) -> String { "192.0.2.\(1 + (count - 1) % 254)" }

    /// The shares are mounted by `start`.
    func mountCommands(for system: StepSystem, root: String) -> String { "" }

    func exec(
        _ script: String, in environment: StepEnvironmentHandle, output: (any StepOutput)?, timeout: TimeInterval
    ) async throws -> ShellResult {
        try await run(script, shell: output.map(streaming) ?? runtime.shell, timeout: timeout)
    }

    func destroy(force: Bool) async throws {
        // `--force` either way: a container gets no time to go on writing.
        try await runtime.cli.teardown(id: id)
    }

    /// The script goes over stdin, out of any argument list.
    private func run(_ script: String, shell: any ShellRunning, timeout: TimeInterval) async throws -> ShellResult {
        try await shell.run(
            [runtime.bin, "exec", "-i", id, "/bin/sh", "-s"], input: Data(script.utf8), cwd: nil, timeout: timeout)
    }
}
