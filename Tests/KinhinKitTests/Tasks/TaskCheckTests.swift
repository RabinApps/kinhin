import XCTest

@testable import KinhinKit

final class TaskCheckTests: XCTestCase {
    private func harness(_ executor: FakeTaskExecutor) -> (check: TaskCheck, store: TaskStore) {
        let store = TaskStore(root: TaskTestDates.temporaryDirectory(), historyLimit: 20)
        let runner = TaskRunner(
            executor: executor, store: store, secrets: FakeTaskSecrets(), retryDelay: { _ in 0 })
        return (TaskCheck(runner: runner, store: store, now: { TaskTestDates.utc("2026-01-02T03:04:05Z") }), store)
    }

    private func task(_ configure: (inout TaskDefinition) -> Void = { _ in }) -> TaskDefinition {
        var task = TaskDefinition(name: "check-me", run: "echo hi", isolation: .none)
        configure(&task)
        return task
    }

    // MARK: - The script

    /// Runs a probe script the way the runner's shell does, and returns its output.
    private func runShell(_ script: String, in folder: URL, path: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        process.currentDirectoryURL = folder
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = path.joined(separator: ":")
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: output, as: UTF8.self)
    }

    func testTheScriptProbesEachToolAndRunsTheTaskUnchanged() {
        let script = TaskCheck.script(for: task { $0.run = "node -v\ngo version\nnpm test" })
        XCTAssertTrue(script.contains("KINHIN_TOOL=$(command -v 'node' 2>/dev/null)"), script)
        XCTAssertTrue(script.contains("KINHIN_TOOL=$(command -v 'go' 2>/dev/null)"), script)
        XCTAssertTrue(script.contains("KINHIN_CHECK tool=%s state=found version=%s"))
        XCTAssertTrue(script.contains("KINHIN_CHECK tool=%s state=missing"))
        XCTAssertTrue(script.contains("printf 'KINHIN_CHECK run=started"))
        XCTAssertTrue(script.contains("\nnpm test\n"), "the task's own run is verbatim:\n\(script)")
        XCTAssertTrue(script.contains("exit $KINHIN_CHECK_RUN_EXIT"))
    }

    func testABuiltinIsFoundWithNoVersionAndAnExecutableKeepsItsVersion() throws {
        // A tool that is a real file, so the probe asks it for its version.
        let folder = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tool = folder.appendingPathComponent("kinhin-fake-tool")
        try "#!/bin/sh\necho 1.2.3\n".write(to: tool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)

        let commands = ["set", "echo", "kinhin-fake-tool"]
        let script = TaskCheck.script(for: task { $0.run = "set -e\necho hi\nkinhin-fake-tool --run" })
        let log = try runShell(script, in: folder, path: ["/usr/bin", "/bin", folder.path])
        let tools = TaskCheck.tools(from: log, commands: commands)

        XCTAssertEqual(tools.map(\.command), commands, log)
        XCTAssertEqual(tools.map(\.state), [.found, .found, .found], log)
        XCTAssertNil(tools[0].version, "a builtin has no --version to ask:\n\(log)")
        XCTAssertNil(tools[1].version, log)
        XCTAssertEqual(tools[2].version, "1.2.3", log)
        XCTAssertFalse(log.contains("invalid option"), "a builtin's version is not asked:\n\(log)")
    }

    func testAMissingToolHasAVersionlessMissingRow() throws {
        let folder = TaskTestDates.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = TaskCheck.script(for: task { $0.run = "kinhin-no-such-tool --run" })
        let log = try runShell(script, in: folder, path: ["/usr/bin", "/bin"])
        let tools = TaskCheck.tools(from: log, commands: ["kinhin-no-such-tool"])
        XCTAssertEqual(tools, [.init(command: "kinhin-no-such-tool", state: .missing)], log)
    }

    func testTheCommandsTheRunNamesAreTheOnesProbed() {
        let script = TaskCheck.script(for: task { $0.run = "jq . config.json\ndocker build ." })
        XCTAssertTrue(script.contains("command -v 'jq'"), "a tool no catalog lists is still probed:\n\(script)")
        XCTAssertTrue(script.contains("command -v 'docker'"), script)
    }

    func testToolsTheRunInstallsFirstAreProbedAfterTheInstall() throws {
        let run = "kinhin-toolchain install node@22 || exit 1\n# copied\nnode --version"
        let script = TaskCheck.script(for: task { $0.run = run })
        let install = try XCTUnwrap(script.range(of: "kinhin-toolchain install node@22 || exit 1\n"))
        let probe = try XCTUnwrap(script.range(of: "command -v 'node'"))
        XCTAssertLessThan(install.upperBound, probe.lowerBound, script)
        XCTAssertEqual(script.components(separatedBy: "toolchain install").count, 2, "installed once:\n\(script)")
        XCTAssertTrue(script.contains("run=started\\n'\n# copied\nnode --version\n"), script)

        XCTAssertNil(TaskCheck.leadingInstall(in: "echo a\nkinhin-toolchain install node").install)
        XCTAssertNil(TaskCheck.leadingInstall(in: "kinhin-toolchain install \\\n  node").install)
    }

    func testAShellKeywordIsNotProbed() {
        let script = TaskCheck.script(for: task { $0.run = "if true; then\n  jq .\nfi" })
        XCTAssertTrue(script.contains("command -v 'jq'"), script)
        XCTAssertFalse(script.contains("command -v 'if'"), "a keyword is not a tool:\n\(script)")
        XCTAssertFalse(script.contains("command -v 'fi'"), script)
    }

    func testAFunctionAndACasePatternAreNotTools() {
        let script = TaskCheck.script(
            for: task {
                $0.run = """
                    #!/bin/bash
                    build() {
                      jq . package.json
                    }
                    function deploy {
                      docker start app
                    }
                    case "$1" in
                      start|stop)
                        docker start app
                        ;;
                      *)
                        echo usage
                        ;;
                    esac
                    build
                    """
            })
        XCTAssertTrue(script.contains("command -v 'jq'"), "a real tool keeps its row:\n\(script)")
        XCTAssertTrue(script.contains("command -v 'docker'"), script)
        XCTAssertFalse(script.contains("command -v 'build'"), "a function is not a tool:\n\(script)")
        XCTAssertFalse(script.contains("command -v 'function'"), script)
        XCTAssertFalse(script.contains("command -v 'deploy'"), script)
        XCTAssertFalse(script.contains("command -v 'start'"), script)
        XCTAssertFalse(script.contains("command -v 'stop'"), script)
    }

    func testAQuotedValueIsNotACommand() {
        let script = TaskCheck.script(
            for: task {
                $0.run = """
                    #!/bin/bash
                    targets="docker and jq are here"
                    jq . package.json
                    echo "please run: docker ps"
                    """
            })
        XCTAssertTrue(script.contains("command -v 'jq'"), "a real command keeps its row:\n\(script)")
        XCTAssertFalse(script.contains("command -v 'and'"), "a word from a quote is not a tool:\n\(script)")
        XCTAssertFalse(script.contains("command -v 'are'"), script)
        XCTAssertFalse(script.contains("command -v 'docker'"), "a quoted word runs nothing:\n\(script)")
    }

    func testACommandThatIsNotAPlainToolNameIsNotProbed() {
        let script = TaskCheck.script(for: task { $0.run = "node -v\n$(whoami)" })
        XCTAssertTrue(script.contains("command -v 'node'"))
        XCTAssertFalse(script.contains("command -v '$(whoami)'"), script)
    }

    func testRepeatedCommandsAreProbedOnce() {
        let script = TaskCheck.script(for: task { $0.run = "npm ci\nnpm test" })
        XCTAssertEqual(script.components(separatedBy: "command -v 'npm'").count - 1, 1, script)
    }

    func testACheckRunsOnceWithNoRetriesArtifactsOrAlert() {
        let checked = TaskCheck.checked(
            task {
                $0.retries = 5
                $0.artifacts = ["*.log"]
                $0.concurrency = .forbid
                $0.timeout = 3_600
                $0.run = "node -v"
                $0.notify = true
            }, timeout: 600)

        XCTAssertEqual(checked.retries, 0)
        XCTAssertEqual(checked.artifacts, [])
        XCTAssertEqual(checked.concurrency, .allow)
        XCTAssertEqual(checked.timeout, 600)
        XCTAssertFalse(checked.notify)
        XCTAssertTrue(checked.run.contains("command -v 'node'"))
    }

    func testAShortTaskTimeoutIsKept() {
        let checked = TaskCheck.checked(task { $0.timeout = 30 }, timeout: 600)
        XCTAssertEqual(checked.timeout, 30)
    }

    // MARK: - Reading the log

    func testTheProbeRowsAreReadWithTheirVersions() {
        let log = """
            KINHIN_CHECK tool=node state=found version=v22.1.0
            KINHIN_CHECK tool=go state=missing
            KINHIN_CHECK run=started
            KINHIN_CHECK run=exit code=0
            """
        let tools = TaskCheck.tools(from: log, commands: ["node", "go", "cargo"])
        XCTAssertEqual(tools.map(\.command), ["node", "go", "cargo"])
        XCTAssertEqual(tools.map(\.state), [.found, .missing, .unknown])
        XCTAssertEqual(tools.first?.version, "v22.1.0")
    }

    func testAVersionWithSpacesIsKeptWhole() {
        let tool = TaskCheck.tool(from: "KINHIN_CHECK tool=go state=found version=go version go1.27 darwin/arm64")
        XCTAssertEqual(tool?.version, "go version go1.27 darwin/arm64")
    }

    func testARunThatExitsBeforeTheProbeFinishesLeavesToolsUnknown() {
        let tools = TaskCheck.tools(from: "KINHIN_CHECK tool=node state=found version=v22\n", commands: ["node", "go"])
        XCTAssertEqual(tools.map(\.state), [.found, .unknown])
    }

    // MARK: - A whole check

    func testACheckReportsTheToolsAndTheRunResult() async {
        let executor = FakeTaskExecutor(
            .init(
                exitCode: 0,
                output: [
                    "KINHIN_CHECK tool=node state=found version=v22.1.0\n",
                    "KINHIN_CHECK tool=go state=missing\n",
                    "KINHIN_CHECK run=started\n",
                    "hello\n",
                    "KINHIN_CHECK run=exit code=0\n",
                ]))
        let (check, store) = harness(executor)
        let report = await check.run(task { $0.run = "node -v\ngo version" })

        XCTAssertEqual(report.tools.map(\.state), [.found, .missing])
        XCTAssertEqual(report.missing, ["go"])
        XCTAssertEqual(report.runStatus, .succeeded)
        XCTAssertEqual(report.runExitCode, 0)
        XCTAssertFalse(report.succeeded, "a missing tool fails the check even when the run passed")
        XCTAssertEqual(report.exitCode, 1)
        XCTAssertTrue(report.summary.contains("missing go"), report.summary)
        XCTAssertEqual(report.checkedAt, TaskTestDates.utc("2026-01-02T03:04:05Z"))
        XCTAssertEqual(executor.requests.count, 1)
        XCTAssertEqual(executor.requests.first?.task.name, "check-me")
        let stored = await store.run(task: "check-me")
        XCTAssertEqual(stored?.trigger, .check)
    }

    func testACleanCheckPassesAndExitsZero() async {
        let executor = FakeTaskExecutor(
            .init(output: ["KINHIN_CHECK tool=node state=found version=v22\n", "KINHIN_CHECK run=exit code=0\n"]))
        let (check, _) = harness(executor)
        let report = await check.run(task { $0.run = "node -v" })
        XCTAssertTrue(report.succeeded)
        XCTAssertEqual(report.exitCode, 0)
        XCTAssertEqual(report.summary, "1 tool found · the run succeeded")
    }

    func testAFailedRunFailsTheCheckEvenWhenEveryToolIsThere() async {
        let executor = FakeTaskExecutor(
            .init(
                exitCode: 2,
                output: ["KINHIN_CHECK tool=node state=found version=v22\n", "KINHIN_CHECK run=exit code=2\n"]))
        let (check, _) = harness(executor)
        let report = await check.run(task { $0.run = "node -v" })
        XCTAssertEqual(report.runStatus, .failed)
        XCTAssertEqual(report.runExitCode, 2)
        XCTAssertFalse(report.succeeded)
        XCTAssertTrue(report.summary.contains("run failed"), report.summary)
    }

    func testARunThatFailsBeforeTheProbeSaysTheToolsWereNotProbed() {
        let report = TaskCheckReport(
            task: "t", runID: "r", checkedAt: TaskTestDates.utc("2026-01-02T03:04:05Z"),
            tools: [.init(command: "set", state: .unknown), .init(command: "echo", state: .unknown)],
            runStatus: .failed, runExitCode: nil, logTail: "")
        XCTAssertEqual(report.notProbed, ["set", "echo"])
        XCTAssertEqual(report.missing, [])
        XCTAssertFalse(report.succeeded)
        XCTAssertEqual(report.summary, "2 tools not probed · the run failed (exit ?)")
    }

    func testAMissingToolAndAnUnprobedOneAreBothReported() {
        let report = TaskCheckReport(
            task: "t", runID: "r", checkedAt: TaskTestDates.utc("2026-01-02T03:04:05Z"),
            tools: [.init(command: "jq", state: .missing), .init(command: "docker", state: .unknown)],
            runStatus: .failed, runExitCode: 127, logTail: "")
        XCTAssertEqual(report.summary, "missing jq, 1 tool not probed · the run failed (exit 127)")
    }

    func testTheReportSurvivesJSON() throws {
        let report = TaskCheckReport(
            task: "t", runID: "abc12345", checkedAt: TaskTestDates.utc("2026-01-02T03:04:05Z"),
            tools: [.init(command: "node", state: .found, version: "v22"), .init(command: "go", state: .missing)],
            runStatus: .succeeded, runExitCode: 0, logTail: "hello")
        let data = try JSONEncoder().encode(report)
        XCTAssertEqual(try JSONDecoder().decode(TaskCheckReport.self, from: data), report)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["task"] as? String, "t")
    }
}
