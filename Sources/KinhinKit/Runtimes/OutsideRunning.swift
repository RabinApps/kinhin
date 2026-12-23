import Foundation

/// What the fleet, the clean-up commands and the doctor ask of runners that stay outside their guest
/// (`OutsideRunner`). Whether an instance is one is read from its directory on disk, so it survives a daemon restart
/// and the loss of the fleet's records.
protocol OutsideRunning: Sendable {
    /// What is missing on this Mac to start one, with the command that repairs it; nil when all is there.
    func missingPrerequisite(tartPath: String?) -> String?
    /// The same, for one whose steps run in Apple containers: the runtime checks `container` itself.
    func missingContainerPrerequisite() -> String?
    /// The same, for one whose steps run in Docker containers on a Linux host: Docker, the runner's sandbox, the disk.
    func missingDockerPrerequisite() -> String?
    /// Creates the instance's directory and writes `spec`. Safe to repeat.
    func prepare(_ spec: OutsideRunner.Spec) throws
    /// Starts the helper with the Bitbucket credential `bundle`.
    func start(id: String, runner: String, bundle: String) async throws
    func isRunning(id: String) -> Bool
    /// Ends the instance's processes. Its VM and directory stay.
    func stop(id: String) async
    func existingIDs() throws -> [String]
    /// Whether `id` is such an instance.
    func owns(_ id: String) -> Bool
    /// What the instance's helper was started with; nil when `id` is no such instance or its spec cannot be read.
    func spec(of id: String) -> OutsideRunner.Spec?
    /// The runner's own log, oldest line first; nil when it has none yet.
    func log(id: String, runner: String) throws -> Data?
    /// Deletes the instance's directory, with its disk.
    func removeDirectory(id: String) async throws
}

extension OutsideRunning {
    /// Takes the instance away for good. The helper goes first, since it would start another environment; the
    /// directory goes last, so a removal that fails half-way is still found, and repeated, as this kind of instance.
    func remove(id: String, tart: (any TartControlling)?) async throws {
        await stop(id: id)
        try await StepEnvironments.removeLeftover(of: spec(of: id), id: id, tart: tart)
        try await removeDirectory(id: id)
    }

    /// Whether `id` is such an instance and its steps run in `kind`. One whose spec cannot be read counts as a Tart VM,
    /// as every instance of an earlier kinhin was.
    func owns(_ id: String, environment kind: StepEnvironmentKind) -> Bool {
        guard owns(id) else { return false }
        return (spec(of: id).map(StepEnvironments.kind(of:)) ?? .tartVM) == kind
    }
}

/// The real ones, under `base`.
struct LiveOutsideRunners: OutsideRunning {
    var base: URL = OutsideRunner.base
    var agentDirectory: URL = HostRuntime.defaultAgentDir
    var host: HostOS = .current
    var findExecutable: @Sendable (_ name: String, _ override: String?) -> String? = {
        Paths.findExecutable(named: $0, override: $1)
    }
    /// A system file's text; nil when it cannot be read (tests give their own).
    var readFile: @Sendable (_ path: String) -> String? = { path in
        // Unreadable reads as missing, and the check names what to fix.
        try? String(contentsOfFile: path, encoding: .utf8)
    }

    static func program(in agentDirectory: URL = HostRuntime.defaultAgentDir) -> URL {
        agentDirectory.appendingPathComponent("bitbucket-runner", isDirectory: true)
    }

    func missingPrerequisite(tartPath: String?) -> String? {
        if let missing = missingAgent() { return missing }
        if findExecutable("tart", tartPath) == nil { return "tart is not installed: kinhin setup repair tart" }
        if findExecutable("softnet", nil) == nil { return "Softnet is not installed: kinhin setup repair tart" }
        return nil
    }

    func missingContainerPrerequisite() -> String? {
        guard findExecutable("container", nil) != nil else {
            return Self.missingContainerCLI(path: AppleContainerRuntime.resolvedBinaryPath)
        }
        return missingAgent()
    }

    /// In the order a fresh Ubuntu host lacks them: Docker, then the runner's sandbox (bubblewrap, its relay `socat`,
    /// Landlock), then the steps' disk (`fuse2fs`, which `dockerd` can bind only with `user_allow_other`), then the
    /// runner itself.
    func missingDockerPrerequisite() -> String? {
        guard findExecutable("docker", nil) != nil else {
            return Self.missingDockerCLI(path: DockerRuntime.resolvedBinaryPath)
        }
        let packages: [(tool: String, package: String, use: String)] = [
            ("bwrap", "bubblewrap", "the Bitbucket runner's sandbox"),
            ("socat", "socat", "the Bitbucket runner's way out of its sandbox"),
            ("fuse2fs", "fuse2fs", "the steps' disk"),
            ("fusermount3", "fuse3", "the steps' disk"),
        ]
        for (tool, package, use) in packages where findExecutable(tool, nil) == nil {
            return "\(tool), for \(use), is not installed: sudo apt-get install -y \(package)"
        }
        if !Self.allowsOtherUsers(fuseConf: readFile("/etc/fuse.conf")) {
            return "Docker cannot reach the steps' disk without user_allow_other in /etc/fuse.conf: "
                + "echo user_allow_other | sudo tee -a /etc/fuse.conf"
        }
        if !Self.enablesLandlock(lsm: readFile("/sys/kernel/security/lsm")) {
            return "this kernel does not run Landlock, which keeps the Bitbucket runner from running what it writes: "
                + "use a kernel with landlock in /sys/kernel/security/lsm (Ubuntu 22.04 or later has it)"
        }
        return missingAgent()
    }

    static func missingDockerCLI(path: String) -> String {
        "the docker CLI is not installed at '\(path)': kinhin setup repair docker"
    }

    /// Whether `/etc/fuse.conf` has a `user_allow_other` line that is not a comment.
    static func allowsOtherUsers(fuseConf: String?) -> Bool {
        (fuseConf ?? "").split(whereSeparator: \.isNewline).contains { line in
            let setting = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            return setting.trimmingCharacters(in: .whitespaces) == "user_allow_other"
        }
    }

    /// Whether the kernel's list of security modules (`capability,landlock,yama`) has Landlock.
    static func enablesLandlock(lsm: String?) -> Bool {
        (lsm ?? "").split(separator: ",").contains { $0.trimmingCharacters(in: .whitespacesAndNewlines) == "landlock" }
    }

    static func missingContainerCLI(path: String) -> String {
        "the Apple container CLI is not installed at '\(path)': brew install container && container system start --enable-kernel-install"
    }

    /// The runner package and its JDK, which run on this host rather than in the image.
    func missingAgent() -> String? {
        let program = Self.program(in: agentDirectory)
        let java = OutsideRunnerProgram.javaHome(program: program, host: host).appendingPathComponent("bin/java").path
        let manager = FileManager.default
        guard RunnerAgentSpec.bitbucket.host.isInstalled(in: agentDirectory) else {
            let machine = host == .macOS ? "this Mac" : "this host"
            return "the Bitbucket runner is not installed on \(machine): kinhin setup repair host-agent"
        }
        // The repair skips an agent whose launcher is there, so a lost JDK needs the folder gone first.
        guard manager.isExecutableFile(atPath: java) else {
            return "the Bitbucket runner's JDK is missing: delete \(program.path), then kinhin setup repair host-agent"
        }
        return nil
    }

    func prepare(_ spec: OutsideRunner.Spec) throws { try OutsideRunner.prepare(spec, in: base) }

    func start(id: String, runner: String, bundle: String) async throws {
        try await OutsideRunner.start(id: id, runner: runner, bundle: bundle, in: base)
    }

    func isRunning(id: String) -> Bool { OutsideRunner.isRunning(id: id, in: base) }

    func stop(id: String) async { await OutsideRunner.stop(id: id, in: base) }

    func existingIDs() throws -> [String] { try OutsideRunner.existingIDs(in: base) }

    func owns(_ id: String) -> Bool {
        FileManager.default.fileExists(atPath: OutsideRunner.directory(for: id, in: base).path)
    }

    func spec(of id: String) -> OutsideRunner.Spec? {
        // No directory or no readable spec: the caller treats it as an earlier kinhin's, a Tart VM.
        guard let layout = try? OutsideRunnerLayout(directory: OutsideRunner.directory(for: id, in: base)),  // as above
            let data = try? Data(contentsOf: layout.spec)  // as above
        else { return nil }
        return try? JSONDecoder().decode(OutsideRunner.Spec.self, from: data)  // as above
    }

    /// With what the helper rotated away: a step that prints a lot pushes its own first line out of the newest file.
    /// That one is read first, so a rotation in between repeats lines and loses none.
    func log(id: String, runner: String) throws -> Data? {
        let file = OutsideRunner.logFile(for: id, runner: runner, in: base)
        let newest = try contents(of: file)
        let older = try contents(of: URL(fileURLWithPath: file.path + ".1"))
        guard newest != nil || older != nil else { return nil }
        return (older ?? Data()) + (newest ?? Data())
    }

    private func contents(of file: URL) throws -> Data? {
        do { return try Data(contentsOf: file) } catch CocoaError.fileReadNoSuchFile { return nil }
    }

    /// A disk still mounted in there, by a helper that was killed, is detached first: removing through it would leave it
    /// mounted, and its image taking space.
    func removeDirectory(id: String) async throws {
        let directory = OutsideRunner.directory(for: id, in: base)
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        #if canImport(Darwin)
            try await OutsideRunnerVolume(layout: try OutsideRunnerLayout(directory: directory)).remove()
        #endif
        try RunDirectory.remove(directory)
    }
}
