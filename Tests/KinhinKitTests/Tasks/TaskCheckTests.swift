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

    func testTheScriptProbesEachToolAndRunsTheTaskUnchanged() {
        let script = TaskCheck.script(for: task { $0.run = "node -v\ngo version\nnpm test" })
        XCTAssertTrue(script.contains("if command -v node >/dev/null 2>&1; then"))
        XCTAssertTrue(script.contains("if command -v go >/dev/null 2>&1; then"))
        XCTAssertTrue(script.contains("KINHIN_CHECK tool=%s state=found version=%s"))
        XCTAssertTrue(script.contains("KINHIN_CHECK tool=%s state=missing"))
        XCTAssertTrue(script.contains("printf 'KINHIN_CHECK run=started"))
        XCTAssertTrue(script.contains("\nnpm test\n"), "the task's own run is verbatim:\n\(script)")
        XCTAssertTrue(script.contains("exit $KINHIN_CHECK_RUN_EXIT"))
    }

    func testTheCommandsTheRunNamesAreTheOnesProbed() {
        let script = TaskCheck.script(for: task { $0.run = "jq . config.json\ndocker build ." })
        XCTAssertTrue(script.contains("command -v jq"), "a tool no catalog lists is still probed:\n\(script)")
        XCTAssertTrue(script.contains("command -v docker"), script)
    }

    func testAShellKeywordIsNotProbed() {
        let script = TaskCheck.script(for: task { $0.run = "if true; then\n  jq .\nfi" })
        XCTAssertTrue(script.contains("command -v jq"), script)
        XCTAssertFalse(script.contains("command -v if"), "a keyword is not a tool:\n\(script)")
        XCTAssertFalse(script.contains("command -v fi"), script)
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
        XCTAssertTrue(script.contains("command -v jq"), "a real tool keeps its row:\n\(script)")
        XCTAssertTrue(script.contains("command -v docker"), script)
        XCTAssertFalse(script.contains("command -v build"), "a function is not a tool:\n\(script)")
        XCTAssertFalse(script.contains("command -v function"), script)
        XCTAssertFalse(script.contains("command -v deploy"), script)
        XCTAssertFalse(script.contains("command -v start"), script)
        XCTAssertFalse(script.contains("command -v stop"), script)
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
        XCTAssertTrue(script.contains("command -v jq"), "a real command keeps its row:\n\(script)")
        XCTAssertFalse(script.contains("command -v and"), "a word from a quote is not a tool:\n\(script)")
        XCTAssertFalse(script.contains("command -v are"), script)
        XCTAssertFalse(script.contains("command -v docker"), "a quoted word runs nothing:\n\(script)")
    }

    func testACommandThatIsNotAPlainToolNameIsNotProbed() {
        let script = TaskCheck.script(for: task { $0.run = "node -v\n$(whoami)" })
        XCTAssertTrue(script.contains("command -v node"))
        XCTAssertFalse(script.contains("command -v '$(whoami)'"), script)
    }

    func testRepeatedCommandsAreProbedOnce() {
        let script = TaskCheck.script(for: task { $0.run = "npm ci\nnpm test" })
        XCTAssertEqual(script.components(separatedBy: "command -v npm").count - 1, 1, script)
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
        XCTAssertTrue(checked.run.contains("command -v node"))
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
