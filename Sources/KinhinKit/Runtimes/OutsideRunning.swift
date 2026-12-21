import Foundation

/// What the fleet, the clean-up commands and the doctor ask of runners that stay outside their guest
/// (`OutsideRunner`). Whether an instance is one is read from its directory on disk, so it survives a daemon restart
/// and the loss of the fleet's records.
protocol OutsideRunning: Sendable {
    /// What is missing on this Mac to start one, with the command that repairs it; nil when all is there.
    func missingPrerequisite(tartPath: String?) -> String?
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
    /// The runner's own log, oldest line first; nil when it has none yet.
    func log(id: String, runner: String) throws -> Data?
    /// Deletes the instance's directory, with its disk.
    func removeDirectory(id: String) async throws
}

extension OutsideRunning {
    /// Takes the instance away for good. The helper goes first, since it would start another VM; the directory goes
    /// last, so a removal that fails half-way is still found, and repeated, as this kind of instance.
    func remove(id: String, tart: (any TartControlling)?) async throws {
        await stop(id: id)
        if let tart { try await TartRuntime.removeVM(id, tart: tart) }
        try await removeDirectory(id: id)
    }
}

/// The real ones, under `base`.
struct LiveOutsideRunners: OutsideRunning {
    var base: URL = OutsideRunner.base
    var agentDirectory: URL = HostRuntime.defaultAgentDir
    var findExecutable: @Sendable (_ name: String, _ override: String?) -> String? = {
        Paths.findExecutable(named: $0, override: $1)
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

    /// The runner package and its JDK, which run on this Mac rather than in the image.
    func missingAgent() -> String? {
        let program = Self.program(in: agentDirectory)
        let java = program.appendingPathComponent("jdk/Contents/Home/bin/java").path
        let manager = FileManager.default
        guard RunnerAgentSpec.bitbucket.host.isInstalled(in: agentDirectory) else {
            return "the Bitbucket runner is not installed on this Mac: kinhin setup repair host-agent"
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
