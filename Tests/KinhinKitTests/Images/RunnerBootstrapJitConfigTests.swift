import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A single JIT runner (a one-runner Tart VM, a one-runner container, every host runner) starts `run.sh` with its
/// encoded config in `ACTIONS_RUNNER_INPUT_JITCONFIG`, read from an owner-only `.kinhin-jitconfig` that is removed
/// before `run.sh` starts: the config is in no process's arguments, which `ps` shows to every user of the machine and
/// prints into the log of any job that runs it. The isolated runners use the same body (`RunnerUserIsolationTests`).
final class RunnerBootstrapJitConfigTests: XCTestCase {
    /// Base64 in practice; quotes, `$(…)` and backticks prove the value stays one literal string.
    private let config = "eyJh'b$(touch PWN)`id`c\"d=="

    func testSingleRunnerScriptsKeepTheConfigOutOfArgv() throws {
        for script in [
            RunnerBootstrap.jitRegistrationScript(encodedJitConfig: config, name: "vm"),
            RunnerBootstrap.jitRegistrationScript(
                encodedJitConfig: config, name: "vm", agentDirectory: "~/actions-runner-2",
                agentTemplate: "~/actions-runner", runnerVersion: "2.325.0"),
            RunnerBootstrap.linuxJitRegistrationScript(encodedJitConfig: config, name: "vm"),
        ] {
            XCTAssertFalse(script.contains("--jitconfig"), script)
            XCTAssertTrue(script.contains("(umask 077; rm -f .kinhin-jitconfig && printf '%s' "), script)
            XCTAssertTrue(
                script.contains(
                    "nohup sh -c \(RunnerBootstrap.shellQuote(RunnerBootstrap.jitConfigFileRunBody)) sh .kinhin-jitconfig"
                ),
                script)
            try assertBashParses(script)
        }
    }

    /// The body every JIT start shares reads, exports and removes the file before `exec`.
    func testTheRunBodyRemovesTheFileBeforeRunShStarts() {
        let body = RunnerBootstrap.jitConfigFileRunBody
        let read = try? XCTUnwrap(body.range(of: "ACTIONS_RUNNER_INPUT_JITCONFIG=\"$(cat \"$1\")\""))
        let remove = try? XCTUnwrap(body.range(of: "rm -f \"$1\""))
        let exec = try? XCTUnwrap(body.range(of: "exec ./run.sh"))
        XCTAssertNotNil(read)
        if let read, let remove, let exec {
            XCTAssertLessThan(read.lowerBound, remove.lowerBound)
            XCTAssertLessThan(remove.lowerBound, exec.lowerBound)
        }
        XCTAssertTrue(body.contains("export ACTIONS_RUNNER_INPUT_JITCONFIG"), body)
    }

    /// Host mode starts every runner, one or several, through `jitRegistrationScript`.
    func testHostRunnersKeepTheConfigOutOfArgv() throws {
        let agentDir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-jit-\(UUID().uuidString)")
        let runtime = HostRuntime(shell: FakeShell(), agentDir: agentDir)
        let name = "kinhin-jit-test-\(UUID().uuidString)"
        // The script builder creates the instance's work directory.
        defer { try? FileManager.default.removeItem(at: runtime.workDirectory(for: name)) }
        let names = FleetEngine.runnerNames(for: name, count: 2)
        let script = try runtime.githubRegistrationScript(
            RegistrationRequest(
                forge: scaleSetForge(), token: "",
                runnerTokens: Dictionary(uniqueKeysWithValues: names.map { ($0, config) }),
                name: name, runnerCount: 2,
                route: RepoRoute(repo: "acme/widgets", image: "img", ephemeral: true, bootTimeout: 5), labels: nil))
        XCTAssertFalse(script.contains("--jitconfig"), script)
        XCTAssertEqual(script.components(separatedBy: "sh .kinhin-jitconfig").count - 1, 2, script)
    }

    /// Runs the macOS and Linux scripts against a fake `run.sh` that records what it was started with.
    func testRunShGetsTheConfigInItsEnvironmentAndNotItsArguments() throws {
        let cases: [(String, (String, String) -> String)] = [
            (
                "mac",
                { dir, pid in
                    RunnerBootstrap.jitRegistrationScript(
                        encodedJitConfig: self.config, name: "vm", agentDirectory: dir, pidFile: pid)
                }
            ),
            (
                "linux",
                { dir, pid in
                    RunnerBootstrap.linuxJitRegistrationScript(
                        encodedJitConfig: self.config, name: "vm", agentDirectory: dir, pidFile: pid)
                }
            ),
        ]
        for (label, makeScript) in cases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-jit-\(UUID().uuidString)")
            let agent = root.appendingPathComponent("agent")
            try FileManager.default.createDirectory(at: agent, withIntermediateDirectories: true)
            let pidFile = root.appendingPathComponent("runner.pid")
            defer {
                if let pid = try? String(contentsOf: pidFile, encoding: .utf8)
                    .trimmingCharacters(in: .whitespacesAndNewlines), let value = Int32(pid)
                {
                    kill(value, SIGKILL)
                }
                try? FileManager.default.removeItem(at: root)
            }
            let observed = root.appendingPathComponent("observed")
            try write(
                """
                #!/bin/bash
                {
                  printf 'argc=%s\\n' "$#"
                  printf 'env=%s\\n' "$ACTIONS_RUNNER_INPUT_JITCONFIG"
                  if [ -e .kinhin-jitconfig ]; then echo file=present; else echo file=gone; fi
                } > \(RunnerBootstrap.shellQuote(observed.path))
                exec sleep 30
                """, to: agent.appendingPathComponent("run.sh"))
            try write("#!/bin/bash\nexit 0\n", to: agent.appendingPathComponent("config.sh"))

            XCTAssertEqual(try runOnStdin(makeScript(agent.path, pidFile.path), home: root), 0, label)
            let lines = try String(contentsOf: observed, encoding: .utf8).split(separator: "\n").map(String.init)
            XCTAssertEqual(lines, ["argc=0", "env=\(config)", "file=gone"], label)
            XCTAssertFalse(FileManager.default.fileExists(atPath: agent.appendingPathComponent("PWN").path), label)
        }
    }

    // MARK: helpers

    private func scaleSetForge() -> GitHubScaleSetForge {
        let account = AccountConfig(
            name: "github", forge: .github, scope: "acme/widgets", labels: ["kinhin"], scaleSet: .init(name: "kinhin"))
        let listener = GitHubScaleSetListener(
            client: GitHubScaleSetClient(credentials: GitHubCredentials(token: "t", scope: "acme/widgets")),
            scaleSetIdSupplier: { 1 }, ownerName: "acme", pollInterval: .seconds(99))
        return GitHubScaleSetForge(account: account, token: "token", client: FakeGitHub(), listener: listener)
    }

    private func write(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    /// Runs `script` as the runtimes do: on bash's standard input, so the script is in no argv.
    private func runOnStdin(_ script: String, home: URL) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-s"]
        process.currentDirectoryURL = home
        process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
        let input = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.runWithClearSignalMask()
        input.fileHandleForWriting.write(Data(script.utf8))
        try input.fileHandleForWriting.close()
        process.waitForExit()
        return process.terminationStatus
    }

    private func assertBashParses(_ script: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-n", "-c", script]
        try process.runWithClearSignalMask()
        process.waitForExit()
        XCTAssertEqual(process.terminationStatus, 0, "bash -n rejected:\n\(script)", file: file, line: line)
    }
}
