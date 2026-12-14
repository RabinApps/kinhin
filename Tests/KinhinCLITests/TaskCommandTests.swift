import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin

final class TaskCommandTests: XCTestCase {
    private func configFile(_ yaml: String = "labels: [self-hosted]\n") throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-task-cli-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("config.yaml")
        try yaml.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testOperandsSkipTheValuesOfValueFlags() {
        let rest = ["nightly", "--run", "echo hi", "--cron", "0 3 * * *", "--json", "--env", "A=1"]
        XCTAssertEqual(TaskCommand.operands(rest), ["nightly"])
        XCTAssertEqual(TaskCommand.operands(["--run", "x", "name"]), ["name"])
    }

    func testRepeatableFlagsCollectEveryValue() {
        let rest = ["t", "--env", "A=1", "--env", "B=2", "--network", "example.com"]
        XCTAssertEqual(TaskCommand.values(of: "--env", in: rest), ["A=1", "B=2"])
        XCTAssertEqual(TaskCommand.pairs(["A=1", "B=x=y"], flag: "--env"), ["A": "1", "B": "x=y"])
    }

    func testAddWritesAValidatedTaskToTheConfig() throws {
        let url = try configFile()
        try TaskCommand.add(
            [
                "nightly", "--run", "./backup.sh", "--cron", "0 3 * * *", "--timezone", "UTC", "--retries", "2",
                "--secret",
                "API_KEY=backup-key", "--missed", "run-once", "--no-notify",
            ], configURL: url)
        let task = try XCTUnwrap(try ConfigLoader.load(from: url).tasks.first)
        XCTAssertEqual(task.name, "nightly")
        XCTAssertEqual(task.retries, 2)
        XCTAssertEqual(task.missed, .runOnce)
        XCTAssertEqual(task.secrets, ["API_KEY": "backup-key"])
        XCTAssertFalse(task.notify)
        let written = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(written.contains("--run"), "flags never reach the file")
    }

    func testAddWritesTheSandboxProfile() throws {
        let url = try configFile()
        try TaskCommand.add(
            ["web", "--run", "npm ci", "--runtime", "sandboxed", "--profile", "node"], configURL: url)
        XCTAssertEqual(try XCTUnwrap(try ConfigLoader.load(from: url).tasks.first).profile, .node)
        XCTAssertEqual(TaskCommand.operands(["--profile", "node", "web"]), ["web"])
    }

    func testSetSecretReadsTheValueFromTheReaderAndSavesItUnderTheItem() throws {
        let saved = Mutex<(String, String)?>(nil)
        try TaskCommand.setSecret(
            ["backup-key", "--token-stdin"], read: { " s3cret \n" },
            save: { value, item in saved.withLock { $0 = (value, item) } })
        let value = saved.withLock { $0 }
        XCTAssertEqual(value?.0, "s3cret")
        XCTAssertEqual(value?.1, "backup-key")
    }

    func testTableAlignsColumnsAndLeavesTheLastOneUnpadded() {
        let text = TaskCommand.table(["A", "BB"], [["xxx", "1"], ["y", "2"]])
        XCTAssertEqual(text, "A    BB\nxxx  1\ny    2")
    }

    func testTheCatalogRoutesEveryTaskSubcommand() throws {
        for name in ["add", "list", "run", "logs", "history", "enable", "disable", "set-secret"] {
            let invocation = try CommandResolver.resolve(["task", name])
            XCTAssertEqual(invocation.command, .task)
            XCTAssertEqual(invocation.subcommand, name)
        }
        XCTAssertThrowsError(try CommandResolver.resolve(["task", "frobnicate"]))
        XCTAssertThrowsError(try CommandResolver.resolve(["task"]))
    }
}
