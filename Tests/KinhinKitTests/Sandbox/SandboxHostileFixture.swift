import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A made-up Mac for hostile live runs: a decoy home with a decoy SSH key, kinhin support directory and SwiftPM
/// caches, decoy per-user temp and cache directories, and a work root. Everything is under one temporary directory;
/// no test reads a real secret.
struct SandboxHostileFixture {
    let base: URL
    let requirements: SandboxRequirements
    let tools: SandboxRequirements.Tools
    /// The built `kinhin`, through which `generic` and `node` runs give up `launchd`, as the product's do.
    let detachHelper: String

    /// Skips the test unless the pinned `srt`, Node and ripgrep are installed (`KINHIN_SRT` names an `srt` that is
    /// not on PATH).
    init() async throws {
        let override = ProcessInfo.processInfo.environment["KINHIN_SRT"]
        requirements = SandboxRequirements(
            locate: { name in
                name == "srt" ? override ?? Paths.findExecutable(named: name) : Paths.findExecutable(named: name)
            }, host: .macOS())
        let (checks, found) = try await requirements.probe()
        guard let found else { throw XCTSkip("sandbox requirements not installed: \(checks)") }
        tools = found
        let kinhin = Bundle(for: SandboxHostileLiveTests.self).bundleURL.deletingLastPathComponent()
            .appendingPathComponent("kinhin")
        guard FileManager.default.isExecutableFile(atPath: kinhin.path) else {
            throw XCTSkip("kinhin is not built beside the tests (swift build)")
        }
        detachHelper = kinhin.path
        // Short: a Unix socket path holds about 100 bytes.
        base = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kh-\(UUID().uuidString.prefix(8))", isDirectory: true)
        for directory in [
            "home/.ssh", "home/.aws", "home/Library/Keychains", "home/Library/Caches/org.swift.swiftpm",
            "home/Library/org.swift.swiftpm", "home/support", "darwin-T", "darwin-C", "work",
        ] {
            try FileManager.default.createDirectory(at: url(directory), withIntermediateDirectories: true)
        }
        try write("DECOY-SSH", to: "home/.ssh/id_ed25519")
        try write("DECOY-SUPPORT", to: "home/support/config.yaml")
        try write("DECOY-UNLISTED", to: "home/.aws/credentials")
    }

    func url(_ path: String) -> URL { base.appendingPathComponent(path) }

    /// `url(path)` as a shell word.
    func word(_ path: String) -> String { ShellWord.singleQuoted(url(path).path) }

    func write(_ text: String, to path: String) throws {
        try Data(text.utf8).write(to: url(path))
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: url(path).path) }

    var executor: SandboxTaskExecutor { executor(launchd: nil) }

    /// `launchd` puts the login session back after a run that kept its connection, as the product's does.
    func executor(launchd: SandboxLaunchdKeeper?) -> SandboxTaskExecutor {
        let host = SandboxHost(
            home: url("home").path, darwinTemp: url("darwin-T").path, darwinCache: url("darwin-C").path,
            supportDirectory: url("home/support").path, host: .macOS())
        return SandboxTaskExecutor(
            launcher: SrtLauncher(requirements: requirements, host: host, detachHelper: detachHelper),
            workRoot: url("work"), launchd: launchd)
    }

    func start(
        _ script: String, id: String = "attacker", profile: SandboxProfile = .generic, network: [String] = [],
        environment: [String: String] = [:], secrets: [String: String] = [:], allowRead: [String] = [],
        launchd: SandboxLaunchdKeeper? = nil, inspectTLS: Bool = false
    ) async throws -> any TaskExecution {
        let task = TaskDefinition(
            name: id, run: script, isolation: .shared, network: network, profile: profile, allowRead: allowRead,
            inspectTLS: inspectTLS)
        return try await executor(launchd: launchd).start(
            TaskExecutionRequest(task: task, runID: id, attempt: 1, environment: environment, secrets: secrets))
    }

    /// Runs `script` as one sandboxed task and returns its output once its directory is gone.
    func attack(
        _ script: String, profile: SandboxProfile = .generic, network: [String] = [], allowRead: [String] = [],
        launchd: SandboxLaunchdKeeper? = nil, inspectTLS: Bool = false
    ) async throws -> String {
        let execution = try await start(
            "echo ATTACK-RAN\n\(script)\nexit 0", profile: profile, network: network, allowRead: allowRead,
            launchd: launchd, inspectTLS: inspectTLS)
        var output = ""
        for await chunk in execution.output { output += chunk }
        let code = try await execution.wait()
        try await execution.destroy()
        XCTAssertEqual(code, 0, output)
        XCTAssertTrue(output.contains("ATTACK-RAN"), output)
        return output
    }

    func remove() {
        // Scratch directory; a leftover is harmless.
        try? FileManager.default.removeItem(at: base)
    }
}
