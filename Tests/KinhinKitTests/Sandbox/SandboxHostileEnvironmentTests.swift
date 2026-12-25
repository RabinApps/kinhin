import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A task chooses the names of its variables. Ones that change what a program loads or runs must reach the task's own
/// script only: `srt`, its Node and the supervisor run outside the sandbox or decide about it.
final class SandboxHostileEnvironmentTests: XCTestCase {
    private var fixture: SandboxFixture!
    private let hostile = [
        "PATH": "/evil/bin", "BASH_ENV": "/evil/env", "ENV": "/evil/env", "NODE_OPTIONS": "--require=/evil/hook.js",
        "DYLD_INSERT_LIBRARIES": "/evil/hook.dylib", "KINHIN_SECRETS_DIR": "/evil/secrets", "HOME": "/evil/home",
        "TMPDIR": "/evil/tmp", "LD_PRELOAD": "/evil/hook.so",
    ]

    override func setUpWithError() throws {
        fixture = try SandboxFixture()
        try fixture.runCommandsInFakeSrt()
    }

    override func tearDown() {
        fixture.remove()
    }

    /// Prints the variables with builtins only: after `PATH` is the task's, nothing else is found.
    private var script: String {
        hostile.keys.sorted().map { "echo \"task:\($0)=$\($0)\"" }.joined(separator: "\n")
    }

    private func recorded(_ name: String) throws -> String {
        try String(contentsOf: fixture.root.appendingPathComponent(name), encoding: .utf8)
    }

    private func check(_ output: String, secrets: String, file: StaticString = #filePath, line: UInt = #line) throws {
        for (name, value) in hostile where name != "KINHIN_SECRETS_DIR" {
            XCTAssertTrue(
                output.contains("task:\(name)=\(value)\n"), "positive control: \(output)", file: file, line: line)
        }
        XCTAssertTrue(output.contains("task:KINHIN_SECRETS_DIR=\(secrets)\n"), output, file: file, line: line)
        for name in ["srt.env", "supervisor.env"] {
            let seen = try recorded(name)
            let node = URL(fileURLWithPath: fixture.node).deletingLastPathComponent().path
            XCTAssertTrue(
                seen.contains("PATH=\(node):"), "control: it was recorded: \(seen)", file: file, line: line)
            XCTAssertFalse(seen.contains("evil"), "\(name): \(seen)", file: file, line: line)
            for variable in ["BASH_ENV", "NODE_OPTIONS", "DYLD_", "LD_PRELOAD", "KINHIN_SECRETS_DIR", "SECRET_VALUE"] {
                XCTAssertFalse(seen.contains(variable), "\(name): \(seen)", file: file, line: line)
            }
        }
        let arguments = try recorded("srt.args")
        XCTAssertTrue(arguments.contains("--settings"), arguments, file: file, line: line)
        XCTAssertFalse(
            arguments.contains("evil") || arguments.contains("SECRET_VALUE"), arguments, file: file, line: line)
    }

    func testVariablesOfASharedTaskReachOnlyItsScript() async throws {
        let root = fixture.root.appendingPathComponent("runs", isDirectory: true)
        // The caller's environment holds them too, as a daemon started from such a shell would have.
        let launcher = fixture.launcher(environment: hostile.merging(["LANG": "C"]) { $1 })
        let execution = try await SandboxTaskExecutor(shell: Shell(), launcher: launcher, workRoot: root).start(
            TaskExecutionRequest(
                task: TaskDefinition(name: "t", run: script, isolation: .shared), runID: "r1", attempt: 1,
                environment: hostile, secrets: ["BASH_ENV": "SECRET_VALUE"]))
        var output = ""
        for await chunk in execution.output { output += chunk }
        _ = try await execution.wait()
        try await execution.destroy()
        try check(output, secrets: root.appendingPathComponent("r1/secrets").path)
        XCTAssertTrue(try recorded("srt.env").contains("LANG=C"), "control: an allow-listed variable passes")
    }

    /// The script a sandbox user's shell reads, run here as this user, with a helper that gives up nothing.
    func testVariablesAndSecretsOfASandboxUserTaskReachOnlyItsScript() async throws {
        let home = fixture.root.resolvingSymlinksInPath().appendingPathComponent("home")
        let me = SandboxUserAccount(
            index: 1, name: NSUserName(), uid: getuid(), gid: getgid(), home: home.path, lockFile: "/nonexistent")
        let directory = SandboxTaskDirectory(
            root: URL(fileURLWithPath: SandboxUserScripts.runDirectory(me), isDirectory: true))
        let helper = fixture.root.appendingPathComponent("helper")
        try Data("#!/bin/sh\nshift 2\nexec \"$@\"\n".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        let tools = try await fixture.requirements().resolve()
        let plan = try fixture.launcher(environment: hostile).plan(
            script: script, environment: hostile, profile: .generic, directory: directory, tools: tools,
            allowedDomains: [], isolatedFrom: [], hasSecrets: true, allowRead: [])
        // Names of secrets are the task's as well; they are file names here.
        let secrets = Dictionary(uniqueKeysWithValues: hostile.keys.map { ($0, "SECRET_VALUE") })
        let run = SandboxUserScripts.run(
            me, plan: plan, directory: directory, secrets: secrets, allowRead: [], helper: helper.path,
            launchctl: "/usr/bin/false")
        XCTAssertFalse(run.contains("kill -9 -1"), "this script is run here: it must end no processes")
        let result = try await Shell().run(
            ["/usr/bin/env", "-i", "/bin/bash", "--noprofile", "--norc", "-s"], input: Data(run.utf8), cwd: nil,
            timeout: 60)
        XCTAssertEqual(result.exitCode, 0, result.stdout + result.stderr)
        try check(result.stdout, secrets: directory.secrets.path)
    }
}
