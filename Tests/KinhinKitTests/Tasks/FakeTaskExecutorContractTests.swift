import XCTest

@testable import KinhinKit

/// Pins `FakeTaskExecutor` to the real `HostTaskExecutor`: the same scenarios run against both and must agree on the
/// exit code, the output, cancellation, artifacts and teardown.
final class FakeTaskExecutorContractTests: XCTestCase {
    private func request(
        _ run: String = "true", env: [String: String] = [:], artifacts: [String] = [], runID: String = UUID().uuidString
    ) -> TaskExecutionRequest {
        TaskExecutionRequest(
            task: TaskDefinition(name: "t", run: run, isolation: .none, artifacts: artifacts), runID: runID, attempt: 1,
            environment: env)
    }

    private func secretRequest(_ run: String, runID: String = "run1") -> TaskExecutionRequest {
        TaskExecutionRequest(
            task: TaskDefinition(name: "t", run: run, isolation: .none), runID: runID, attempt: 1, environment: [:],
            secrets: ["API_KEY": "decoy-secret\n'quoted'"])
    }

    private func real() -> HostTaskExecutor {
        HostTaskExecutor(workRoot: TaskTestDates.temporaryDirectory())
    }

    private static func collect(_ execution: any TaskExecution) async -> String {
        var text = ""
        for await chunk in execution.output { text += chunk }
        return text
    }

    func testExitCodeAndOutputAgree() async throws {
        let real = try await real().start(request("echo out; echo err >&2; exit 3"))
        async let realText = Self.collect(real)
        let realCode = try await real.wait()
        let fake = try await FakeTaskExecutor(.init(exitCode: 3, output: ["out\n", "err\n"])).start(request())
        async let fakeText = Self.collect(fake)
        let fakeCode = try await fake.wait()
        let (realOut, fakeOut) = await (realText, fakeText)
        XCTAssertEqual(realCode, fakeCode)
        XCTAssertEqual(
            Set(realOut.split(separator: "\n")), Set(fakeOut.split(separator: "\n")), "stderr is merged into the stream"
        )
        try await real.destroy()
    }

    func testCancelEndsAHeldProcessWithCancellationErrorInBoth() async throws {
        let real = try await real().start(request("sleep 30"))
        let fake = try await FakeTaskExecutor(.init(holds: true)).start(request())
        for execution in [real, fake] {
            let waiting = Task { try await execution.wait() }
            try await Task.sleep(for: .milliseconds(100))
            await execution.cancel()
            await execution.cancel()  // twice is fine
            do {
                _ = try await waiting.value
                XCTFail("a cancelled wait must throw")
            } catch {
                XCTAssertTrue(error is CancellationError, "\(type(of: execution)): \(error)")
            }
            try await execution.destroy()
        }
    }

    func testArtifactsMatchByPatternAndAreCopiedRelative() async throws {
        let real = try await real().start(
            request("mkdir -p out && echo A > out/a.txt && echo B > out/b.log && echo C > c.txt"))
        _ = try await real.wait()
        let fake = try await FakeTaskExecutor(.init(files: ["out/a.txt": "A\n", "out/b.log": "B\n", "c.txt": "C\n"]))
            .start(request())
        for execution in [real, fake] {
            let destination = TaskTestDates.temporaryDirectory()
            let copied = try await execution.collectArtifacts(matching: ["out/*.txt", "c.txt"], into: destination)
            XCTAssertEqual(copied.sorted(), ["c.txt", "out/a.txt"])
            XCTAssertEqual(
                try String(contentsOf: destination.appendingPathComponent("out/a.txt"), encoding: .utf8), "A\n")
            let none = try await execution.collectArtifacts(matching: [], into: TaskTestDates.temporaryDirectory())
            XCTAssertTrue(none.isEmpty)
        }
        try await real.destroy()
    }

    // MARK: - HostTaskExecutor only

    func testTheEnvironmentIsExportedNotPassedInArgv() async throws {
        let shell = ArgvRecordingShell()
        let execution = try await HostTaskExecutor(shell: shell, workRoot: TaskTestDates.temporaryDirectory())
            .start(request("echo $API_KEY", env: ["API_KEY": "hunter2-hunter2"]))
        _ = try await execution.wait()
        let call = try XCTUnwrap(shell.calls.first)
        XCTAssertFalse(call.argv.joined(separator: " ").contains("hunter2"), "a secret in argv shows in ps")
        XCTAssertTrue(call.input.contains("export API_KEY='hunter2-hunter2'"))
        XCTAssertTrue(call.input.hasSuffix("echo $API_KEY\n"))
        XCTAssertEqual(
            call.argv.prefix(3).map { $0 }, ["/usr/bin/env", "-i", call.argv[2]], "starts from a clean environment")
        try await execution.destroy()
    }

    func testRealProcessSeesTheEnvironmentAndNothingFromTheDaemon() async throws {
        setenv("KINHIN_TOKEN_LEAK_PROBE", "daemon-secret", 1)
        defer { unsetenv("KINHIN_TOKEN_LEAK_PROBE") }
        let execution = try await real().start(
            request("echo \"[$GREETING][$KINHIN_TOKEN_LEAK_PROBE][$KINHIN_TASK]\"", env: ["GREETING": "it's here"]))
        async let text = Self.collect(execution)
        let code = try await execution.wait()
        XCTAssertEqual(code, 0)
        let output = await text
        XCTAssertEqual(output.trimmingCharacters(in: .whitespacesAndNewlines), "[it's here][][t]")
        try await execution.destroy()
    }

    func testASecretIsAnOwnerOnlyFileAndNeverAVariableOrAnArtifact() async throws {
        let root = TaskTestDates.temporaryDirectory()
        let execution = try await HostTaskExecutor(shell: Shell(), workRoot: root).start(
            secretRequest(
                """
                stat -c %a "$KINHIN_SECRETS_DIR" "$KINHIN_SECRETS_DIR/API_KEY" 2>/dev/null \\
                    || stat -f %Lp "$KINHIN_SECRETS_DIR" "$KINHIN_SECRETS_DIR/API_KEY"
                cat "$KINHIN_SECRETS_DIR/API_KEY"; echo
                env | grep -c decoy-secret
                ln -s "$KINHIN_SECRETS_DIR/API_KEY" link
                """))
        async let text = Self.collect(execution)
        _ = try await execution.wait()
        let output = await text
        XCTAssertEqual(output, "700\n600\ndecoy-secret\n'quoted'\n0\n")
        let collected = try await execution.collectArtifacts(
            matching: ["*", "*/*"], into: TaskTestDates.temporaryDirectory())
        XCTAssertEqual(collected, [], "neither the secrets nor a link to one is collected")
        let secrets = root.appendingPathComponent("run1/secrets")
        XCTAssertTrue(FileManager.default.fileExists(atPath: secrets.path))
        try await execution.destroy()
        XCTAssertFalse(FileManager.default.fileExists(atPath: secrets.path))
    }

    func testASweepRemovesTheSecretsOfADeadRunAndNotOfALiveOne() async throws {
        let root = TaskTestDates.temporaryDirectory()
        let live = try await HostTaskExecutor(shell: Shell(), workRoot: root).start(
            secretRequest("true", runID: "live"))
        _ = try await live.wait()
        // As a killed process leaves it: the files, and a lock file nobody holds.
        let dead = root.appendingPathComponent("dead")
        try TaskSecretFiles.write(["API_KEY": "decoy"], to: dead.appendingPathComponent("secrets"))
        try Data().write(to: dead.appendingPathComponent(TaskSecretFiles.ownerLockName))
        TaskSecretFiles.sweep(root)
        let exists = { FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path) }
        XCTAssertFalse(exists("dead/secrets"))
        XCTAssertTrue(exists("dead"), "only the secrets go: something may still be working in the directory")
        XCTAssertTrue(exists("live/secrets/API_KEY"))
        try await live.destroy()
    }

    func testASecretIsNeitherInTheScriptNorInArgv() async throws {
        let shell = ArgvRecordingShell()
        let root = TaskTestDates.temporaryDirectory()
        let execution = try await HostTaskExecutor(shell: shell, workRoot: root).start(secretRequest("true"))
        _ = try await execution.wait()
        let call = try XCTUnwrap(shell.calls.first)
        XCTAssertFalse((call.argv.joined(separator: " ") + call.input).contains("decoy-secret"))
        XCTAssertTrue(
            call.input.contains("export KINHIN_SECRETS_DIR='\(root.appendingPathComponent("run1/secrets").path)'"))
        try await execution.destroy()
    }

    func testDestroyRemovesTheWorkingDirectory() async throws {
        let root = TaskTestDates.temporaryDirectory()
        let execution = try await HostTaskExecutor(shell: Shell(), workRoot: root).start(
            request("touch x", runID: "run1"))
        _ = try await execution.wait()
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("run1/work/x").path))
        try await execution.destroy()
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("run1").path))
    }

    func testSymlinksOutOfTheWorkingDirectoryAreNotCollected() async throws {
        let outside = TaskTestDates.temporaryDirectory().appendingPathComponent("secret.txt")
        try Data("private".utf8).write(to: outside)
        let execution = try await real().start(request("ln -s '\(outside.path)' leak.txt; echo ok > fine.txt"))
        _ = try await execution.wait()
        let copied = try await execution.collectArtifacts(matching: ["*.txt"], into: TaskTestDates.temporaryDirectory())
        XCTAssertEqual(copied, ["fine.txt"])
        try await execution.destroy()
    }
}

/// A shell that records what it was asked to run and answers success.
private final class ArgvRecordingShell: ShellRunning {
    struct Call {
        var argv: [String]
        var input: String
    }

    private let recorded = Locked<[Call]>([])
    var calls: [Call] { recorded.withLock { $0 } }

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        throw ShellError.launchFailed("the executor must feed its script on stdin")
    }

    func run(_ argv: [String], input: Data, cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        recorded.withLock { $0.append(Call(argv: argv, input: String(decoding: input, as: UTF8.self))) }
        return ShellResult(exitCode: 0, stdout: "", stderr: "")
    }
}
