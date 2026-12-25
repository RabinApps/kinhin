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
            ], configURL: url, host: .macOS())
        let task = try XCTUnwrap(try ConfigLoader.load(from: url, host: .macOS()).tasks.first)
        XCTAssertEqual(task.name, "nightly")
        XCTAssertEqual(task.retries, 2)
        XCTAssertEqual(task.missed, .runOnce)
        XCTAssertEqual(task.secrets, ["API_KEY": TaskSecret(keychain: "backup-key")])
        XCTAssertFalse(task.notify)
        let written = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(written.contains("--run"), "flags never reach the file")
    }

    func testAddWritesAnEnvSecretUnderTheDefaultStrictIsolation() throws {
        let url = try configFile()
        try TaskCommand.add(
            ["nightly", "--run", "./deploy.sh", "--env-secret", "API_TOKEN=deploy-token"], configURL: url,
            host: .macOS())
        let task = try XCTUnwrap(try ConfigLoader.load(from: url, host: .macOS()).tasks.first)
        XCTAssertEqual(task.isolation, .strict)
        XCTAssertEqual(task.secrets, ["API_TOKEN": TaskSecret(keychain: "deploy-token", env: true)])
        let written = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(written.contains("env: true"), written)
    }

    func testFileAndEnvSecretsCanShareATaskButNotAName() throws {
        let entries = try TaskCommand.secretEntries(
            file: ["FILE_ONLY": "item-a"], env: ["API_TOKEN": "item-b"])
        XCTAssertEqual(entries["FILE_ONLY"], TaskSecret(keychain: "item-a"))
        XCTAssertEqual(entries["API_TOKEN"], TaskSecret(keychain: "item-b", env: true))
        XCTAssertThrowsError(try TaskCommand.secretEntries(file: ["API_TOKEN": "a"], env: ["API_TOKEN": "b"])) {
            error in
            XCTAssertEqual((error as? CLIError)?.exit, .usage)
            XCTAssertTrue(error.localizedDescription.contains("both --secret and --env-secret"), "\(error)")
        }
        XCTAssertEqual(TaskCommand.operands(["t", "--env-secret", "A=1"]), ["t"])
    }

    func testAddWritesTheSandboxProfile() throws {
        let url = try configFile()
        try TaskCommand.add(
            ["web", "--run", "npm ci", "--runtime", "sandboxed", "--profile", "node"], configURL: url, host: .macOS())
        XCTAssertEqual(try XCTUnwrap(try ConfigLoader.load(from: url, host: .macOS()).tasks.first).profile, .node)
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

    func testSetSecretFromFileTrimsTheFileAndNeverAsksTheReader() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-secret-\(UUID().uuidString)")
        try "  from-a-file \n".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let saved = Mutex<(String, String)?>(nil)
        try TaskCommand.setSecret(
            ["backup-key", "--from-file", file.path],
            read: {
                XCTFail("read the prompt"); return nil
            },
            save: { value, item in saved.withLock { $0 = (value, item) } })
        let value = saved.withLock { $0 }
        XCTAssertEqual(value?.0, "from-a-file")
        XCTAssertEqual(value?.1, "backup-key")
    }

    func testTableAlignsColumnsAndLeavesTheLastOneUnpadded() {
        let text = TaskCommand.table(["A", "BB"], [["xxx", "1"], ["y", "2"]])
        XCTAssertEqual(text, "A    BB\nxxx  1\ny    2")
    }

    func testTheCatalogRoutesEveryTaskSubcommand() throws {
        for name in [
            "add", "analyze", "check", "list", "run", "logs", "history", "enable", "disable", "set-secret", "secrets",
        ] {
            let invocation = try CommandResolver.resolve(["task", name])
            XCTAssertEqual(invocation.command, .task)
            XCTAssertEqual(invocation.subcommand, name)
        }
        XCTAssertThrowsError(try CommandResolver.resolve(["task", "frobnicate"]))
        XCTAssertThrowsError(try CommandResolver.resolve(["task"]))
    }

    func testAnalyzePrintsTheSuggestedEntryOnStdout() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-task-analyze-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "#!/bin/bash\nnpm test\n".write(
            to: root.appendingPathComponent("deploy.sh"), atomically: true, encoding: .utf8)

        let text = try await captureStdout {
            try await TaskCommand.analyze([root.appendingPathComponent("deploy.sh").path])
        }
        XCTAssertTrue(text.hasPrefix("tasks:\n  - name: deploy"), text)
        XCTAssertTrue(text.contains("run:"), text)
        XCTAssertTrue(text.contains("timeout:"), text)
    }

    /// Runs `body` with stdout sent to a scratch file, and returns what it wrote.
    private func captureStdout(_ body: () async throws -> Void) async throws -> String {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: file) }
        let out = try FileHandle(forWritingTo: file)
        let fd = FileHandle.standardOutput.fileDescriptor
        let saved = dup(fd)
        fflush(nil)
        dup2(out.fileDescriptor, fd)
        try await body()
        fflush(nil)
        dup2(saved, fd)
        close(saved)
        try? out.close()
        return try String(contentsOf: file, encoding: .utf8)
    }
}
